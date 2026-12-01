# frozen_string_literal: true

module ForecastEngine
  # Parameter grids for the exponential smoothing methods (brief 6.3).
  # Built from integers so that every grid value is the closest double to the
  # decimal it represents (0.15, not 0.15000000000000002).
  module Grid
    FINE = (1..19).map { |i| (i * 5) / 100.0 }.freeze   # 0.05, 0.10, ..., 0.95
    COARSE = (1..9).map { |i| i / 10.0 }.freeze          # 0.1, 0.2, ..., 0.9
  end
end
