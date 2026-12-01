module ForecastEngine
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

      # the forced method passed the back-test but blew up on the full series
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

    def decide_seasonality
      if @n >= Seasonality::MIN_DETECTION_LENGTH
        @detection = Seasonality.detect(@values, @start_month)
      else
        @detection = nil
      end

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

    def full_series_indices
      return [nil, nil] unless @seasonal
      return [@user_indices, :user] if @user_indices

      computed = @detection&.indices || Seasonality.indices(@values, @start_month)
      computed ? [computed, :computed] : [nil, nil]
    end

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

    # keep at least the 2 points SES needs in the training window on short series
    def holdout_length
      [HOLDOUT.fetch(@category), @n - Methods::SimpleExponentialSmoothing::MIN_POINTS].min
    end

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

      score = Accuracy.score(@metric, test, prediction)
      candidate(key, eligible: true, params: model.params, score: score, note: note)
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

    def forced_method_status(candidates)
      return [:auto, nil] unless @forced

      label = METHODS.fetch(@forced)::LABEL
      entry = candidates.find { |c| c["method"] == @forced }

      if entry.nil?
        seasonal_only = SEASONAL_METHODS.include?(@forced) || @forced == Methods::HoltWinters::KEY
        if seasonal_only && !@seasonal
          reason = "it is used only for seasonal series"
        else
          reason = "the rules for a #{@n}-month series do not include it"
        end
        return [:fallback, "#{label} was requested, but #{reason}; the most accurate eligible method was used instead."]
      end

      if !entry["eligible"]
        return [:fallback, "#{label} was requested, but it cannot be used for this series (#{entry['note']}) " \
                           "The most accurate eligible method was used instead."]
      end

      [:user, "#{label} was set by the user. Its hold-out error is shown next to the other candidates for comparison."]
    end

    # lowest score wins, ties go to the simpler method. a user-forced method jumps the queue.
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

    def fit(key, values)
      klass = METHODS.fetch(key)
      if SEASONAL_METHODS.include?(key)
        options = { start_month: @start_month, seasonal_indices: @indices }
      else
        options = {}
      end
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
