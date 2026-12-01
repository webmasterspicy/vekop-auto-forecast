# frozen_string_literal: true

module ForecastEngine
  # Applies the length rules, decides seasonality, back-tests every eligible
  # method on a hold-out window, picks the most accurate one, refits it on
  # the full series and forecasts the horizon (brief 6.1, 6.2, 6.4, 6.5).
  class Selector
    METHODS = {
      Methods::SimpleExponentialSmoothing::KEY => Methods::SimpleExponentialSmoothing,
      Methods::Holt::KEY => Methods::Holt,
      Methods::MaTrend::KEY => Methods::MaTrend,
      Methods::SeasonalMaTrend::KEY => Methods::SeasonalMaTrend,
      Methods::Decomposition::KEY => Methods::Decomposition,
      Methods::HoltWinters::KEY => Methods::HoltWinters
    }.freeze

    HOLDOUT = { short: 3, medium: 6, long: 12 }.freeze
    # In the short category Holt is a candidate only from this length on.
    HOLT_MIN_LENGTH_SHORT = 6
    SEASONAL_METHODS = [Methods::SeasonalMaTrend::KEY, Methods::Decomposition::KEY].freeze

    def initialize(values, start_month:, horizon:, seasonality:, seasonal_indices:, method: nil)
      @values = Validation.values!(values)
      @start_month = Validation.start_month!(start_month)
      @horizon = Validation.horizon!(horizon)
      @setting = Validation.seasonality!(seasonality)
      @user_indices = Validation.seasonal_indices!(seasonal_indices)
      @forced = Validation.method!(method, METHODS.keys)
      @n = @values.size
      @category = ForecastEngine.length_category(@n)
    end

    def run
      decide_seasonality
      return manual_result if @category == :too_short

      @metric = Accuracy.metric_for(@values)
      @holdout = holdout_length
      train = @values[0, @n - @holdout]
      test = @values[@n - @holdout, @holdout]
      candidates = candidate_keys.map { |key| evaluate(key, train, test) }
      @method_source, @method_note = forced_method_status(candidates)
      winner, model, forecast = select_and_refit(candidates)
      winner["selected"] = true
      if @method_source == :user && winner["method"] != @forced
        @method_source = :fallback
        @method_note = "#{METHODS.fetch(@forced)::LABEL} could not produce a forecast on the full series; " \
                       "the most accurate eligible method was used instead."
      end

      build_result(
        status: :ok,
        method: winner["method"],
        method_label: winner["label"],
        params: model.params,
        method_source: @method_source,
        method_note: @method_note,
        accuracy: winner["score"],
        accuracy_metric: @metric,
        traffic_light: Accuracy.traffic_light(winner["score"]),
        holdout: @holdout,
        candidates: candidates,
        forecast: forecast
      )
    end

    private

    # -- seasonality ---------------------------------------------------------

    def decide_seasonality
      @detection = @n >= Seasonality::MIN_DETECTION_LENGTH ? Seasonality.detect(@values, @start_month) : nil
      case @setting
      when :seasonal
        @seasonal = true
        @seasonality_source = :user
      when :non_seasonal
        @seasonal = false
        @seasonality_source = :user
      else
        @seasonal = @detection ? @detection.seasonal : false
        @seasonality_source = @detection ? :auto_detected : :not_tested
      end
      @indices, @indices_source = full_series_indices
    end

    # Indices for the full series: the user's if given, otherwise estimated
    # by the ratio-to-moving-average method (needs n >= 24).
    def full_series_indices
      return [nil, nil] unless @seasonal
      return [@user_indices, :user] if @user_indices

      computed = @detection&.indices || Seasonality.indices(@values, @start_month)
      computed ? [computed, :computed] : [nil, nil]
    end

    # -- eligibility ---------------------------------------------------------

    def candidate_keys
      case @category
      when :short
        %w[ses holt]
      when :medium
        %w[ses holt ma_trend] + (@seasonal ? %w[ma_trend_seasonal] : [])
      else
        %w[ses holt] + (@seasonal ? %w[decomposition holt_winters] : %w[ma_trend])
      end
    end

    # h from the length category, shrunk for very short series so that the
    # training window keeps at least the 2 points SES needs.
    def holdout_length
      [HOLDOUT.fetch(@category), @n - Methods::SimpleExponentialSmoothing::MIN_POINTS].min
    end

    # -- back-test -----------------------------------------------------------

    def evaluate(key, train, test)
      klass = METHODS.fetch(key)
      reason = ineligibility(key, klass, train)
      return candidate(key, eligible: false, note: reason) if reason

      options, note = fit_options(key, train)
      return candidate(key, eligible: false, note: note) if options.nil?

      model = klass.fit(train, **options)
      prediction = model.forecast(test.size)
      unless prediction.all?(&:finite?)
        return candidate(key, eligible: false, note: "The back-test forecast is not finite.")
      end

      candidate(key, eligible: true, params: model.params, score: Accuracy.score(@metric, test, prediction),
                     note: note)
    rescue FitError => e
      candidate(key, eligible: false, note: e.message)
    end

    def ineligibility(key, klass, train)
      if key == "holt" && @category == :short && @n < HOLT_MIN_LENGTH_SHORT
        return "Holt is used for series of #{HOLT_MIN_LENGTH_SHORT} or more observations (this one has #{@n})."
      end
      if train.size < klass::MIN_POINTS
        return "The training window (#{train.size} of #{@n} points, hold-out #{@holdout}) is shorter than " \
               "the #{klass::MIN_POINTS} points this method needs."
      end
      if key == "holt_winters" && !train.all?(&:positive?)
        return "Holt-Winters multiplicative needs strictly positive values."
      end

      nil
    end

    # Fit options for the back-test, plus a note on where seasonal indices
    # came from. Returns [nil, reason] when a seasonal method has no indices.
    def fit_options(key, train)
      return [{}, nil] unless SEASONAL_METHODS.include?(key)
      return [nil, missing_indices_note] if @indices.nil?

      base = { start_month: @start_month }
      return [base.merge(seasonal_indices: @user_indices), "Uses the user-entered seasonal indices."] if @user_indices

      if key == Methods::Decomposition::KEY && train.size >= Seasonality::MIN_INDEX_LENGTH
        own = Seasonality.indices(train, @start_month)
        return [base.merge(seasonal_indices: own), "Seasonal indices estimated on the training window."] if own
      end

      [base.merge(seasonal_indices: @indices),
       "The training window (#{train.size} points) is too short to estimate seasonal indices; " \
       "the indices estimated on the full series (#{@n} points) were reused."]
    end

    def missing_indices_note
      "No seasonal indices available: enter 12 monthly indices, or provide at least " \
        "#{Seasonality::MIN_INDEX_LENGTH} observations with a positive moving average for automatic estimation."
    end

    # :auto without a forced method; :user when the forced method is eligible;
    # :fallback (with the reason) when the length rules or the back-test rule
    # it out for this series.
    def forced_method_status(candidates)
      return [:auto, nil] unless @forced

      label = METHODS.fetch(@forced)::LABEL
      entry = candidates.find { |c| c["method"] == @forced }
      if entry.nil?
        seasonal_only = SEASONAL_METHODS.include?(@forced) || @forced == Methods::HoltWinters::KEY
        reason = if seasonal_only && !@seasonal then "it is used only for seasonal series"
                 else "the rules for a #{@n}-month series do not include it"
                 end
        [:fallback, "#{label} was requested, but #{reason}; the most accurate eligible method was used instead."]
      elsif !entry["eligible"]
        [:fallback, "#{label} was requested, but it cannot be used for this series (#{entry['note']}) " \
                    "The most accurate eligible method was used instead."]
      else
        [:user, "#{label} was set by the user. Its hold-out error is shown next to the other candidates for comparison."]
      end
    end

    # Lowest hold-out score wins; ties go to the earlier (simpler) method. A
    # method forced by the user (and eligible) goes first. The winner is
    # refitted on the full series. Should that refit fail to give a finite
    # forecast (not seen in practice), the next-best candidate is used and the
    # failed one is marked in its note.
    def select_and_refit(candidates)
      ranked = candidates.each_with_index.select { |c, _| c["eligible"] }.sort_by { |c, i| [c["score"], i] }
      if @method_source == :user
        ranked = ranked.partition { |c, _| c["method"] == @forced }.flatten(1)
      end
      ranked.each do |winner, _|
        model = fit(winner["method"], @values)
        forecast = model.forecast(@horizon)
        return [winner, model, forecast] if forecast.all?(&:finite?)

        winner["note"] = [winner["note"], "The refit on the full series gave no finite forecast."].compact.join(" ")
      rescue FitError => e
        winner["note"] = [winner["note"], "The refit on the full series failed: #{e.message}"].compact.join(" ")
      end
      raise FitError, "no method produced a forecast"
    end

    # Fit on the full series for the final forecast.
    def fit(key, values)
      klass = METHODS.fetch(key)
      options = SEASONAL_METHODS.include?(key) ? { start_month: @start_month, seasonal_indices: @indices } : {}
      klass.fit(values, **options)
    end

    def candidate(key, eligible:, params: {}, score: nil, note: nil)
      {
        "method" => key,
        "label" => METHODS.fetch(key)::LABEL,
        "eligible" => eligible,
        "params" => params,
        "score" => score,
        "note" => note,
        "selected" => false
      }
    end

    # -- result --------------------------------------------------------------

    def manual_result
      build_result(status: :manual_required, method: nil, method_label: nil, params: {}, method_source: nil,
                   method_note: nil, accuracy: nil, accuracy_metric: nil, traffic_light: nil, holdout: nil,
                   candidates: [], forecast: [])
    end

    def build_result(**attributes)
      Result.new(
        length_category: @category,
        n: @n,
        horizon: @horizon,
        seasonal: @seasonal,
        seasonality_source: @seasonality_source,
        seasonality_test: @detection&.to_h,
        seasonal_indices: @indices,
        seasonal_indices_source: @indices_source,
        **attributes
      )
    end
  end
end
