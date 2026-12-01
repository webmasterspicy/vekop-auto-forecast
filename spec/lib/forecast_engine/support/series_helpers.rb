# frozen_string_literal: true

# Test series for the forecast engine specs. Deterministic: noise comes from
# a seeded Random.
module ForecastEngineSpecHelpers
  # Multiplicative seasonal profile, January first, mean exactly 1.
  PROFILE = [0.8, 0.85, 0.95, 1.0, 1.05, 1.15, 1.25, 1.2, 1.05, 0.95, 0.85, 0.9].freeze

  def seasonal_series(n, level: 100.0, slope: 0.0, noise: 0.0, start_month: 1, profile: PROFILE, seed: 1)
    random = Random.new(seed)
    Array.new(n) do |t|
      factor = profile[(start_month - 1 + t) % 12]
      (level + (slope * t)) * factor * (1.0 + (noise * ((2.0 * random.rand) - 1.0)))
    end
  end

  def trend_series(n, level: 100.0, slope: 0.0, noise: 0.0, seed: 1)
    seasonal_series(n, level: level, slope: slope, noise: noise, profile: Array.new(12, 1.0), seed: seed)
  end

  # Element-wise approximate match for arrays of floats.
  def approximately(values, tolerance = 1e-9)
    values.map { |v| v.nil? ? nil : a_value_within(tolerance).of(v) }
  end

  def candidate(result, method)
    result.candidates.find { |c| c["method"] == method }
  end
end
