# frozen_string_literal: true

# Compares the engine with the statsmodels reference fixture and prints a
# Markdown table of the largest differences (used in docs/forecast_engine.md).
# The same comparisons run as assertions in
# spec/lib/forecast_engine/reference_spec.rb.
#
#   ruby -Ilib script/reference/compare_reference.rb

require "json"
require "forecast_engine"

FIXTURE = File.expand_path("../../spec/fixtures/forecast_engine/reference.json", __dir__)

def differences(ours, theirs)
  pairs = ours.zip(theirs).reject { |_, t| t.nil? }
  abs = pairs.map { |o, t| (o - t).abs }.max
  rel = pairs.map { |o, t| (o - t).abs / [t.abs, 1.0].max }.max
  [pairs.size, abs, rel]
end

reference = JSON.parse(File.read(FIXTURE))
series = reference["series"].transform_values { |s| s["values"] }
horizon = reference["horizon"]
rows = []
hw_seasonal_steps = []
add =->(check, ours, theirs) { rows << [check, *differences(Array(ours), Array(theirs))] }

reference["ses"].each do |ref|
  model = ForecastEngine::Methods::SimpleExponentialSmoothing.fit(series[ref["series"]], alpha: ref["alpha"])
  name = "SES #{ref['series']} (alpha #{ref['alpha']})"
  add.call("#{name}: fitted", model.fitted, ref["fitted"])
  add.call("#{name}: SSE", model.sse, ref["sse"])
  add.call("#{name}: forecast", model.forecast(horizon), ref["forecast"])
end

reference["holt"].each do |ref|
  model = ForecastEngine::Methods::Holt.fit(series[ref["series"]], alpha: ref["alpha"], beta: ref["beta"])
  name = "Holt #{ref['series']} (alpha #{ref['alpha']}, beta #{ref['beta']})"
  add.call("#{name}: fitted", model.fitted, ref["fitted"])
  add.call("#{name}: SSE", model.sse, ref["sse"])
  add.call("#{name}: final level, trend", [model.level, model.trend], [ref["final_level"], ref["final_trend"]])
  add.call("#{name}: forecast", model.forecast(horizon), ref["forecast"])
end

reference["holt_winters"].each do |ref|
  model = ForecastEngine::Methods::HoltWinters.fit(series[ref["series"]], alpha: ref["alpha"], beta: ref["beta"],
                                                                          gamma: ref["gamma"])
  name = "Holt-Winters #{ref['series']} (#{ref['alpha']}, #{ref['beta']}, #{ref['gamma']})"
  level, trend, seasonals = model.initial_state
  add.call("#{name}: initial state", [level, trend, *seasonals],
           [ref["initial_level"], ref["initial_trend"], *ref["initial_seasonal"]])
  add.call("#{name}: fitted", model.fitted, ref["fitted"])
  add.call("#{name}: SSE", model.sse, ref["sse"])
  add.call("#{name}: final level, trend, seasonal factors", [model.level, model.trend, *model.next_seasonal_factors],
           [ref["final_level"], ref["final_trend"], *ref["next_seasonal_factors"]])
  add.call("#{name}: forecast (textbook formula on statsmodels states)", model.forecast(horizon), ref["forecast"])
  steps = (0...horizon).reject { |i| ((i + 1) % 12).zero? }
  add.call("#{name}: statsmodels forecast(), steps other than 12 and 24",
           model.forecast(horizon).values_at(*steps), ref["statsmodels_forecast"].values_at(*steps))
  hw_seasonal_steps << [name, model.forecast(horizon).values_at(11, 23), ref["statsmodels_forecast"].values_at(11, 23)]
end

reference["decomposition"].each do |ref|
  values = series[ref["series"]]
  add.call("Decomposition #{ref['series']}: 2x12 MA trend",
           ForecastEngine::Stats.centred_moving_average2x12(values).compact, ref["trend"].compact)
  add.call("Decomposition #{ref['series']}: seasonal indices",
           ForecastEngine::Seasonality.indices(values, 1), ref["seasonal_indices"])
end

grid_rows = []
reference["grid_search"].each do |kind, refs|
  refs.each do |ref|
    values = series[ref["series"]]
    model = case kind
            when "ses" then ForecastEngine::Methods::SimpleExponentialSmoothing.fit(values)
            when "holt" then ForecastEngine::Methods::Holt.fit(values)
            else ForecastEngine::Methods::HoltWinters.fit(values)
            end
    expected = ref.slice("alpha", "beta", "gamma")
    same = model.params == expected
    grid_rows << [kind, ref["series"], expected, model.params, same, (model.sse - ref["sse"]).abs / ref["sse"].abs]
  end
end

puts "statsmodels #{reference['statsmodels_version']}, numpy #{reference['numpy_version']}"
puts
puts "| Check | Values | Max abs. difference | Max rel. difference |"
puts "|---|---:|---:|---:|"
rows.each { |check, count, abs, rel| puts format("| %s | %d | %.2e | %.2e |", check, count, abs, rel) }
puts
puts "| Grid search | Series | statsmodels argmin | Engine | Same | SSE rel. difference |"
puts "|---|---|---|---|---|---:|"
grid_rows.each do |kind, name, expected, ours, same, rel|
  puts format("| %s | %s | %s | %s | %s | %.2e |", kind, name, expected.values.join(", "), ours.values.join(", "),
              same ? "yes" : "NO", rel)
end

puts
puts "Holt-Winters steps 12 and 24 (statsmodels forecast() uses the seasonal factor of the previous cycle there):"
puts
puts "| Model | Engine step 12 | statsmodels step 12 | Engine step 24 | statsmodels step 24 |"
puts "|---|---:|---:|---:|---:|"
hw_seasonal_steps.each do |name, ours, theirs|
  puts format("| %s | %.4f | %.4f | %.4f | %.4f |", name, ours[0], theirs[0], ours[1], theirs[1])
end

worst = rows.map(&:last).max
puts
puts format("Largest relative difference: %.2e", worst)
exit(worst < 1e-9 && grid_rows.all? { |row| row[4] } ? 0 : 1)
