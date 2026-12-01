# Executes a forecast run: feeds every product's monthly series to the
# forecast engine and stores the chosen method, the candidates' scores, the
# accuracy indicator and the forecast values.
#
# Demo users get a fully automatic forecast (seasonality "auto", no user
# indices). Full users' seasonal settings and indices are passed on, and their
# manual corrections from the previous run are carried over by period.
class ForecastRunner
  def initialize(run)
    @run = run
    @scenario = run.scenario
    @user = run.user || @scenario.user
  end

  def call
    products = load_products
    previous = previous_results
    @run.update!(status: "running", started_at: Time.current, products_total: products.size, products_done: 0)

    products.each_with_index do |product, index|
      forecast_product(product, previous[product.id])
      @run.update_columns(products_done: index + 1, updated_at: Time.current)
    end

    @run.update!(status: "finished", finished_at: Time.current)
    @run
  rescue StandardError => e
    Rails.logger.error("[ForecastRunner] run #{@run.id} failed: #{e.class}: #{e.message}\n#{e.backtrace&.first(10)&.join("\n")}")
    @run.update!(status: "failed", error_message: "#{e.class}: #{e.message}", finished_at: Time.current)
    @run
  end

  private

  def load_products
    scope = @scenario.products.includes(:observations, :seasonal_indices,
                                        product_group: [:seasonal_indices, { parent: :seasonal_indices }])
    scope = scope.where(id: @run.product_ids) if @run.product_ids.present?
    scope.to_a
  end

  def previous_results
    previous_run = @scenario.forecast_runs.unscope(:order).where(status: "finished").where.not(id: @run.id)
                            .order(finished_at: :desc).first
    return {} unless previous_run

    previous_run.forecast_results.includes(:forecast_values).index_by(&:product_id)
  end

  def forecast_product(product, previous_result)
    automatic = @user.demo?
    all_observations = product.observations.to_a
    history_start = automatic ? nil : product.effective_history_start
    observations = history_start ? all_observations.select { |o| o.period >= history_start } : all_observations
    values = observations.map { |o| o.value.to_f }
    user_indices = automatic ? nil : product.effective_user_indices
    seasonality = automatic ? :auto : product.effective_seasonality.to_sym
    method = automatic ? nil : product.effective_method

    engine = ForecastEngine.forecast(
      values,
      start_month: observations.first&.period&.month || 1,
      horizon: @run.horizon,
      seasonality: seasonality,
      seasonal_indices: user_indices,
      method: method
    )

    result = @run.forecast_results.create!(
      product: product,
      status: engine.status.to_s,
      method: engine.method,
      method_label: engine.method_label,
      params: engine.params || {},
      method_source: engine.method_source&.to_s,
      method_note: engine.method_note,
      history_start: history_start,
      accuracy: engine.accuracy,
      accuracy_metric: engine.accuracy_metric,
      length_category: engine.length_category.to_s,
      observations_count: values.size,
      holdout: engine.holdout,
      seasonal: engine.seasonal ? true : false,
      seasonality_source: engine.seasonality_source&.to_s,
      seasonality_test: engine.seasonality_test,
      seasonal_indices: engine.seasonal_indices,
      candidate_scores: engine.candidates || []
    )

    write_values(result, first_forecast_period(all_observations), engine.forecast, previous_result, automatic)

    if engine.seasonal && engine.seasonal_indices && user_indices.nil?
      product.replace_computed_indices!(engine.seasonal_indices)
    end
  end

  def first_forecast_period(observations)
    last = observations.last&.period || @scenario.last_actual_period || Date.current.beginning_of_month.prev_month
    last.next_month
  end

  def write_values(result, first_period, forecast, previous_result, automatic)
    carried = automatic || previous_result.nil? ? {} : previous_result.forecast_values.index_by(&:period)
    rows = Array.new(@run.horizon) do |k|
      period = first_period >> k
      old = carried[period]
      {
        forecast_result_id: result.id,
        period: period,
        engine_value: forecast[k]&.round(4),
        user_value: old&.user_value,
        is_break: old&.is_break || false
      }
    end
    ForecastValue.insert_all(rows, record_timestamps: false)
  end
end
