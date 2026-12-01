# frozen_string_literal: true

module ForecastEngine
  module Methods
    # Simple exponential smoothing (brief 6.3).
    #
    #   level_0 = y_0
    #   level_t = alpha * y_t + (1 - alpha) * level_{t-1}        t = 1 .. n-1
    #   one-step forecast of y_t = level_{t-1}; forecast(h) = level_{n-1} (flat)
    #
    # alpha is chosen from Grid::FINE by minimising the in-sample sum of
    # squared one-step-ahead errors over t = 1 .. n-1 (ties keep the smaller
    # alpha).
    class SimpleExponentialSmoothing
      KEY = "ses"
      LABEL = "Simple exponential smoothing"
      MIN_POINTS = 2

      attr_reader :alpha, :level, :fitted, :sse

      def self.fit(values, alpha: nil, **)
        y = values.map(&:to_f)
        raise ArgumentError, "#{LABEL} needs at least #{MIN_POINTS} observations" if y.size < MIN_POINTS

        new(y, alpha || optimise(y))
      end

      # Grid search; returns the alpha with the smallest SSE.
      def self.optimise(y)
        best_alpha = Grid::FINE.first
        best_sse = Float::INFINITY
        Grid::FINE.each do |alpha|
          sse = sse(y, alpha, best_sse)
          next unless sse < best_sse

          best_sse = sse
          best_alpha = alpha
        end
        best_alpha
      end

      # In-sample SSE. Stops early once the running sum reaches +limit+
      # (such a candidate can no longer win the grid search).
      def self.sse(y, alpha, limit = Float::INFINITY)
        complement = 1.0 - alpha
        level = y[0]
        sse = 0.0
        i = 1
        n = y.size
        while i < n
          error = y[i] - level
          sse += error * error
          return sse if sse >= limit

          level = (alpha * y[i]) + (complement * level)
          i += 1
        end
        sse
      end

      def initialize(y, alpha)
        @alpha = alpha
        complement = 1.0 - alpha
        level = y[0]
        @fitted = [y[0]]
        @sse = 0.0
        1.upto(y.size - 1) do |i|
          @fitted << level
          error = y[i] - level
          @sse += error * error
          level = (alpha * y[i]) + (complement * level)
        end
        @level = level
      end

      def forecast(horizon)
        Array.new(horizon, @level)
      end

      def params
        { "alpha" => @alpha }
      end
    end
  end
end
