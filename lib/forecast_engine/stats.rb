# frozen_string_literal: true

module ForecastEngine
  # Small numerical helpers shared by the forecasting methods.
  # Time indexes are 0-based positions in the series (t = 0 is the oldest
  # observation); calendar months are 0-based as well (0 = January).
  module Stats
    module_function

    def mean(values)
      raise ArgumentError, "mean of an empty list" if values.empty?

      values.sum(0.0) / values.size
    end

    # Ordinary least squares fit of ys = intercept + slope * xs.
    # Returns [intercept, slope]. A zero x-variance gives a flat line.
    def linear_regression(xs, ys)
      raise ArgumentError, "xs and ys differ in length" unless xs.size == ys.size
      raise ArgumentError, "linear regression needs at least 2 points" if xs.size < 2

      mean_x = mean(xs)
      mean_y = mean(ys)
      sxx = 0.0
      sxy = 0.0
      xs.each_with_index do |x, i|
        dx = x - mean_x
        sxx += dx * dx
        sxy += dx * (ys[i] - mean_y)
      end
      slope = sxx.zero? ? 0.0 : sxy / sxx
      [mean_y - (slope * mean_x), slope]
    end

    # Centred 3-point moving average. Returns an array of the same length as
    # the input with nil where the window does not fit (first and last point).
    def centred_moving_average3(values)
      n = values.size
      Array.new(n) do |t|
        next nil if t.zero? || t >= n - 1

        (values[t - 1] + values[t] + values[t + 1]) / 3.0
      end
    end

    # Centred 2x12 moving average (a 12-month average centred on a month):
    #   (0.5*y[t-6] + y[t-5] + ... + y[t+5] + 0.5*y[t+6]) / 12
    # Defined for t = 6 .. n-7; nil elsewhere.
    def centred_moving_average2x12(values)
      n = values.size
      Array.new(n) do |t|
        next nil if t < 6 || t > n - 7

        sum = 0.5 * (values[t - 6] + values[t + 6])
        (t - 5).upto(t + 5) { |k| sum += values[k] }
        sum / 12.0
      end
    end

    # Fit an OLS line through the non-nil points of a sparse series
    # (index => value). Returns [intercept, slope] or nil when fewer than
    # two points are available.
    def line_through(sparse)
      points = []
      sparse.each_with_index { |v, t| points << [t, v] unless v.nil? }
      return nil if points.size < 2

      linear_regression(points.map(&:first), points.map(&:last))
    end

    # Sample autocorrelation at the given lag (the usual estimator with the
    # full-series variance in the denominator, as in statsmodels' acf).
    # Returns 0.0 for a constant series.
    def autocorrelation(values, lag)
      n = values.size
      raise ArgumentError, "lag #{lag} is not smaller than the series length #{n}" if lag >= n

      m = mean(values)
      denominator = values.sum(0.0) { |v| (v - m)**2 }
      return 0.0 if denominator.zero?

      numerator = 0.0
      lag.upto(n - 1) { |t| numerator += (values[t] - m) * (values[t - lag] - m) }
      numerator / denominator
    end

    # Calendar month (0 = January) of position t for a series whose first
    # observation falls in start_month (1..12).
    def month_index(start_month, t)
      (start_month - 1 + t) % 12
    end
  end
end
