# frozen_string_literal: true

module ForecastEngine
  # Seasonal indices and automatic seasonality detection (brief 6.2).
  module Seasonality
    PERIOD = 12
    # Detection is only attempted from this length on (brief 6.2).
    MIN_DETECTION_LENGTH = 24
    # Two full years are needed for the 2x12 moving average to give at least
    # one actual-to-MA ratio for every calendar month.
    MIN_INDEX_LENGTH = 24
    ACF_THRESHOLD = 0.3
    INDEX_THRESHOLD = 0.05

    # Outcome of the detection test. +seasonal+ is the verdict; the numbers
    # are kept so the UI can show why.
    Detection = Struct.new(:seasonal, :acf12, :index_min, :index_max, :index_spread, :indices, :note,
                           keyword_init: true) do
      def to_h
        {
          "seasonal" => seasonal,
          "acf12" => acf12,
          "acf12_threshold" => ACF_THRESHOLD,
          "index_min" => index_min,
          "index_max" => index_max,
          "index_spread" => index_spread,
          "index_spread_threshold" => INDEX_THRESHOLD,
          "note" => note
        }
      end
    end

    module_function

    # Seasonal indices by the ratio-to-moving-average method: for every
    # calendar month, the average of actual / centred 2x12 MA, normalised so
    # the 12 indices average to 1. Returns an Array of 12 Floats (January
    # first), or nil when they cannot be estimated (fewer than 24 points, a
    # non-positive moving average, or a non-positive index).
    def indices(values, start_month)
      return nil if values.size < MIN_INDEX_LENGTH

      ma = Stats.centred_moving_average2x12(values)
      ratios = Array.new(PERIOD) { [] }
      ma.each_with_index do |m, t|
        next if m.nil?
        return nil unless m.positive?

        ratios[Stats.month_index(start_month, t)] << values[t] / m
      end
      return nil if ratios.any?(&:empty?)

      raw = ratios.map { |r| Stats.mean(r) }
      level = Stats.mean(raw)
      return nil unless level.positive?

      result = raw.map { |r| r / level }
      result.all?(&:positive?) ? result : nil
    end

    # Automatic seasonality test for n >= 24 (brief 6.2): seasonal when
    #   * the lag-12 autocorrelation of the detrended series exceeds 0.3, and
    #   * the seasonal indices vary by more than +/-5 % (max > 1.05 or min < 0.95).
    # The series is detrended by dividing by its OLS linear trend, which
    # works from n = 24 on (a 2x12 MA would leave only 12 points at n = 24).
    def detect(values, start_month)
      if values.size < MIN_DETECTION_LENGTH
        raise ArgumentError, "seasonality detection needs at least #{MIN_DETECTION_LENGTH} observations"
      end

      t = (0...values.size).to_a
      intercept, slope = Stats.linear_regression(t, values)
      trend = t.map { |i| intercept + (slope * i) }
      unless trend.all?(&:positive?)
        return Detection.new(seasonal: false,
                             note: "Not tested: the linear trend is not positive over the whole series, " \
                                   "so the multiplicative test is undefined.")
      end

      ratios = values.each_with_index.map { |v, i| v / trend[i] }
      acf12 = Stats.autocorrelation(ratios, PERIOD)
      idx = indices(values, start_month)
      if idx.nil?
        return Detection.new(seasonal: false, acf12: acf12,
                             note: "Not seasonal: seasonal indices could not be estimated " \
                                   "(the moving average is not positive).")
      end

      min = idx.min
      max = idx.max
      spread = idx.map { |s| (s - 1.0).abs }.max
      acf_passed = acf12 > ACF_THRESHOLD
      spread_passed = max > 1.0 + INDEX_THRESHOLD || min < 1.0 - INDEX_THRESHOLD
      Detection.new(seasonal: acf_passed && spread_passed, acf12: acf12, index_min: min, index_max: max,
                    index_spread: spread, indices: idx, note: verdict_note(acf_passed, spread_passed))
    end

    def verdict_note(acf_passed, spread_passed)
      return "Seasonal: both tests passed." if acf_passed && spread_passed
      return "Not seasonal: lag-12 autocorrelation and index spread are both below the thresholds." unless acf_passed || spread_passed
      return "Not seasonal: lag-12 autocorrelation is not above #{ACF_THRESHOLD}." unless acf_passed

      "Not seasonal: seasonal indices stay within +/-#{(INDEX_THRESHOLD * 100).round}%."
    end
    private_class_method :verdict_note
  end
end
