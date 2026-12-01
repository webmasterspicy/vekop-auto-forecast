module Api
  module V1
    class ForecastsController < BaseController
      # POST /api/v1/forecasts  { "plan_id": 12, "horizon": 12, "product_codes": ["P-100"] }
      # Queues a forecast run and returns its id; poll GET /api/v1/forecasts/:id.
      def create
        plan = find_plan
        return render_error(:conflict, "The plan is archived (read-only)") if plan.archived?
        return render_error(:unprocessable_content, "The plan has no data") if plan.products.none?

        horizon = (params[:horizon].presence || plan.horizon).to_i
        max = AppSetting.get(:max_horizon)
        return render_error(:unprocessable_content, "horizon must be between 1 and #{max}") unless (1..max).cover?(horizon)

        product_ids = []
        if params[:product_codes].present?
          codes = Array(params[:product_codes]).map(&:to_s)
          products = plan.products.where(code: codes)
          missing = codes - products.map(&:code)
          return render_error(:unprocessable_content, "Unknown product codes", unknown: missing) if missing.any?

          product_ids = products.map(&:id)
        end

        plan.update!(horizon: horizon)
        run = ForecastRunJob.enqueue(scenario: plan, user: current_user, horizon: horizon,
                                     product_ids: product_ids, source: "api")
        render status: :accepted, json: run_json(run).merge(status_url: api_v1_forecast_url(run))
      end

      # GET /api/v1/forecasts/:id – status and, when finished, the results.
      def show
        run = ForecastRun.joins(:scenario).where(scenarios: { user_id: current_user.id }).find(params[:id])
        json = run_json(run)
        if run.finished?
          plan = ScenarioPlan.new(run.scenario, run: run)
          json[:results] = plan.products.filter_map do |product|
            result = plan.result_for(product)
            next unless result

            {
              product_code: product.code,
              product_name: product.name,
              status: result.status,
              method: result.method,
              method_label: result.method_label,
              method_source: result.method_source,
              method_note: result.method_note,
              params: result.params,
              accuracy: result.accuracy&.to_f,
              accuracy_metric: result.accuracy_metric,
              traffic_light: result.traffic_light,
              seasonal: result.seasonal,
              candidates: result.candidate_scores,
              forecast: plan.calculator(product).rows.map do |row|
                { period: period(row.period), value: row.engine_value, plan: row.plan_value }
              end
            }
          end
        end
        render json: json
      end

      private

      def run_json(run)
        run.as_status_json.merge(plan_id: run.scenario_id, job_id: run.job_id, source: run.source)
      end
    end
  end
end
