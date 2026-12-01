module ForecastEngine
  module Grid
    # build these from integers so each value is the nearest double to the decimal (0.15, not 0.15000000000000002)
    FINE = (1..19).map { |i| (i * 5) / 100.0 }.freeze   # 0.05, 0.10, ..., 0.95
    COARSE = (1..9).map { |i| i / 10.0 }.freeze          # 0.1, 0.2, ..., 0.9
  end
end
