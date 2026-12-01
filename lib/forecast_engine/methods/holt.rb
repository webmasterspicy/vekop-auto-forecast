module ForecastEngine
  module Methods
    # Holt's linear exponential smoothing. level starts at y_0, trend at y_1 - y_0.
    # alpha/beta picked off Grid::FINE (alpha outer, beta inner) by least in-sample SSE.
    class Holt
      KEY = "holt"
      LABEL = "Holt linear exponential smoothing"
      MIN_POINTS = 4 # recursion works from 2, but we want 4 before trusting a trend

      attr_reader :alpha, :beta, :level, :trend, :fitted, :sse

      def self.fit(values, alpha: nil, beta: nil, **)
        y = values.map(&:to_f)
        raise ArgumentError, "#{LABEL} needs at least #{MIN_POINTS} observations" if y.size < MIN_POINTS

        alpha, beta = optimise(y) if alpha.nil? || beta.nil?
        new(y, alpha, beta)
      end

      def self.optimise(y)
        best = [Grid::FINE.first, Grid::FINE.first]
        best_sse = Float::INFINITY
        Grid::FINE.each do |alpha|
          Grid::FINE.each do |beta|
            sse = sse(y, alpha, beta, best_sse)
            next unless sse < best_sse

            best_sse = sse
            best = [alpha, beta]
          end
        end
        best
      end

      def self.sse(y, alpha, beta, limit = Float::INFINITY)
        alpha_c = 1.0 - alpha
        beta_c = 1.0 - beta
        level = y[0]
        trend = y[1] - y[0]
        sse = 0.0
        i = 1
        n = y.size
        while i < n
          prediction = level + trend
          error = y[i] - prediction
          sse += error * error
          return sse if sse >= limit

          new_level = (alpha * y[i]) + (alpha_c * prediction)
          trend = (beta * (new_level - level)) + (beta_c * trend)
          level = new_level
          i += 1
        end
        sse
      end

      def initialize(y, alpha, beta)
        @alpha = alpha
        @beta = beta
        alpha_c = 1.0 - alpha
        beta_c = 1.0 - beta
        level = y[0]
        trend = y[1] - y[0]
        @fitted = [y[0]]
        @sse = 0.0
        1.upto(y.size - 1) do |i|
          prediction = level + trend
          @fitted << prediction
          error = y[i] - prediction
          @sse += error * error
          new_level = (alpha * y[i]) + (alpha_c * prediction)
          trend = (beta * (new_level - level)) + (beta_c * trend)
          level = new_level
        end
        @level = level
        @trend = trend
      end

      def forecast(horizon)
        (1..horizon).map { |h| @level + (h * @trend) }
      end

      def params
        { "alpha" => @alpha, "beta" => @beta }
      end
    end
  end
end
