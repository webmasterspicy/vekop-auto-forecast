module ForecastEngine
  module Methods
    # Holt-Winters, additive trend + multiplicative seasonality, period 12.
    # alpha/beta/gamma off Grid::COARSE by least in-sample SSE. needs two seasons and positive values.
    class HoltWinters
      KEY = "holt_winters"
      LABEL = "Holt-Winters multiplicative"
      PERIOD = 12
      MIN_POINTS = 2 * PERIOD # two seasons to seed the initial state

      attr_reader :alpha, :beta, :gamma, :level, :trend, :seasonals, :fitted, :sse, :initial_state

      def self.fit(values, alpha: nil, beta: nil, gamma: nil, **)
        y = values.map(&:to_f)
        raise ArgumentError, "#{LABEL} needs at least #{MIN_POINTS} observations" if y.size < MIN_POINTS
        raise ArgumentError, "#{LABEL} needs strictly positive values" unless y.all?(&:positive?)

        state = initial_state(y)
        alpha, beta, gamma = optimise(y, state) if alpha.nil? || beta.nil? || gamma.nil?
        new(y, alpha, beta, gamma, state)
      end

      # [level, trend, seasonals(12)] before the first observation (statsmodels' "simple" init)
      def self.initial_state(y)
        first = y[0, PERIOD]
        level = Stats.mean(first)
        trend = (Stats.mean(y[PERIOD, PERIOD]) - level) / PERIOD
        [level, trend, first.map { |v| v / level }]
      end

      def self.optimise(y, state)
        best = nil
        best_sse = Float::INFINITY
        Grid::COARSE.each do |alpha|
          Grid::COARSE.each do |beta|
            Grid::COARSE.each do |gamma|
              sse = sse(y, alpha, beta, gamma, state, best_sse)
              next unless sse < best_sse

              best_sse = sse
              best = [alpha, beta, gamma]
            end
          end
        end
        raise FitError, "#{LABEL} did not produce a finite fit" if best.nil?

        best
      end

      def self.sse(y, alpha, beta, gamma, state, limit = Float::INFINITY)
        alpha_c = 1.0 - alpha
        beta_c = 1.0 - beta
        gamma_c = 1.0 - gamma
        level, trend, initial_seasonals = state
        seasonals = initial_seasonals.dup
        sse = 0.0
        t = 0
        n = y.size
        while t < n
          slot = t % PERIOD
          season = seasonals[slot]
          base = level + trend
          error = y[t] - (base * season)
          sse += error * error
          return sse if sse >= limit

          new_level = (alpha * y[t] / season) + (alpha_c * base)
          trend = (beta * (new_level - level)) + (beta_c * trend)
          seasonals[slot] = (gamma * y[t] / base) + (gamma_c * season)
          level = new_level
          t += 1
        end
        sse
      end

      def initialize(y, alpha, beta, gamma, state)
        @alpha = alpha
        @beta = beta
        @gamma = gamma
        @initial_state = state
        alpha_c = 1.0 - alpha
        beta_c = 1.0 - beta
        gamma_c = 1.0 - gamma
        level, trend, initial_seasonals = state
        seasonals = initial_seasonals.dup
        @fitted = []
        @sse = 0.0
        y.each_with_index do |value, t|
          slot = t % PERIOD
          season = seasonals[slot]
          base = level + trend
          @fitted << (base * season)
          error = value - (base * season)
          @sse += error * error
          new_level = (alpha * value / season) + (alpha_c * base)
          trend = (beta * (new_level - level)) + (beta_c * trend)
          seasonals[slot] = (gamma * value / base) + (gamma_c * season)
          level = new_level
        end
        @n = y.size
        @level = level
        @trend = trend
        @seasonals = seasonals # ring buffer: slot (t % 12) holds the factor for the next period t
      end

      def forecast(horizon)
        factors = next_seasonal_factors
        (1..horizon).map { |h| (@level + (h * @trend)) * factors[(h - 1) % PERIOD] }
      end

      # seasonal factors for the 12 periods after the last observation (element 0 = forecast step 1)
      def next_seasonal_factors
        (0...PERIOD).map { |j| @seasonals[(@n + j) % PERIOD] }
      end

      def params
        { "alpha" => @alpha, "beta" => @beta, "gamma" => @gamma }
      end
    end
  end
end
