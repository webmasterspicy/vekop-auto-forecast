module Api
  module V1
    class PlansController < BaseController
      # GET /api/v1/plans
      def index
        plans = current_user.scenarios.order(:status, :name).includes(:products)
        render json: plans.map { |plan| plan_json(plan) }
      end

      # GET /api/v1/plans/:id/export(.csv)  – plan data as JSON (default) or CSV
      def export
        plan = current_user.scenarios.find(params[:id])
        data = ScenarioPlan.new(plan)

        if request.format.csv? || params[:format].to_s == "csv"
          send_data Exporters.plan_csv(data), filename: "#{plan.name.parameterize}-plan.csv", type: "text/csv"
        else
          render json: plan_json(plan).except(:products).merge(products: data.products.map { |p| product_plan_json(data, p) })
        end
      end

      private

      def plan_json(plan)
        run = plan.latest_run
        {
          id: plan.id, name: plan.name, status: plan.status, horizon: plan.horizon,
          products: plan.products.size, last_forecast_at: run&.finished_at&.iso8601,
          last_forecast_id: run&.id
        }
      end

      def product_plan_json(data, product)
        result = data.result_for(product)
        {
          code: product.code, name: product.name, group_code: product.product_group&.code,
          method: result&.method, accuracy: result&.accuracy&.to_f, accuracy_metric: result&.accuracy_metric,
          traffic_light: result&.traffic_light,
          actuals: data.actuals_for(product).map { |p, v| { period: period(p), value: v } },
          plan: (data.calculator(product)&.rows || []).map do |row|
            { period: period(row.period), engine: row.engine_value, user: row.user_value, plan: row.plan_value, trend_break: row.is_break }
          end
        }
      end
    end
  end
end
