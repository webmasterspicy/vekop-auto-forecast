# Forecast runs for the application specs: either through the real engine
# (run_forecast!) or written directly with known numbers (finished_run +
# add_result) when a spec needs exact plan values.
module ForecastSpecHelpers
  def run_forecast!(scenario, user: scenario.user, horizon: 6, product_ids: [])
    run = scenario.forecast_runs.create!(user: user, horizon: horizon, product_ids: product_ids, source: "web")
    ForecastRunner.new(run).call
    run.reload
  end

  def finished_run(scenario, user: scenario.user, horizon: 6, finished_at: Time.current)
    create(:forecast_run, :finished, scenario: scenario, user: user, horizon: horizon, finished_at: finished_at)
  end

  # engine: the engine values from +start+ on; user_values: {index => value}; breaks: [index]
  def add_result(run, product, engine:, start:, accuracy: 5.0, status: "ok", seasonal_indices: nil,
                 user_values: {}, breaks: [])
    result = run.forecast_results.create!(
      product: product, status: status,
      method: status == "ok" ? "ses" : nil, method_label: status == "ok" ? "Simple exponential smoothing" : nil,
      accuracy: status == "ok" ? accuracy : nil, accuracy_metric: status == "ok" ? "MAPE" : nil,
      length_category: "medium", observations_count: product.observations.count,
      seasonal: seasonal_indices.present?, seasonal_indices: seasonal_indices
    )
    engine.each_with_index do |value, i|
      result.forecast_values.create!(period: start >> i, engine_value: value, user_value: user_values[i],
                                     is_break: breaks.include?(i))
    end
    result.forecast_values.reset
    result
  end
end

RSpec.configure do |config|
  config.include ForecastSpecHelpers
end
