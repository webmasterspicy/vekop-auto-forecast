module Api
  module V1
    # POST /api/v1/series – upload or append time-series data, same fields as the CSV.
    #
    #   { "plan_id": 12, "mode": "append",
    #     "data": [ { "product_code": "P-100", "product_name": "Water", "period": "2017-03",
    #                 "value": 1234.5, "group_code": "BEV" } ] }
    #
    # Instead of plan_id a new plan can be created with "plan_name".
    class SeriesController < BaseController
      def create
        plan = resolve_plan
        return if performed?
        return render_error(:conflict, "The plan is archived (read-only)") if plan.archived?

        mode = Upload::MODES.include?(params[:mode]) ? params[:mode] : "append"
        data = params.require(:data)
        return render_error(:unprocessable_content, "data must be an array of rows") unless data.is_a?(Array)

        rows = data.each_with_index.map do |item, index|
          item = item.respond_to?(:permit) ? item.permit(:product_code, :product_name, :period, :value, :group_code) : {}
          { row: index + 1, product_code: item[:product_code], product_name: item[:product_name],
            period: item[:period], value: item[:value], group_code: item[:group_code] }
        end

        validation = SeriesValidator.new(rows, scenario: plan, user: current_user, mode: mode).call
        if validation.fatal? || validation.valid_rows.empty?
          return render_error(:unprocessable_content, "No rows could be loaded",
                              plan_id: plan.id, issues: validation.issues.map(&:to_h))
        end

        # A plan requested by name is only created once there is data to load.
        plan.save! if plan.new_record?
        stats = SeriesIngest.new(plan, validation.valid_rows, mode: mode).call
        render status: :created, json: {
          plan_id: plan.id,
          rows_received: rows.size,
          rows_loaded: validation.rows_ok,
          rows_rejected: validation.rows_failed,
          products_created: stats.products_created,
          products_updated: stats.products_updated,
          months_interpolated: stats.interpolated,
          series: validation.series,
          issues: validation.issues.map(&:to_h)
        }
      end

      private

      def resolve_plan
        if params[:plan_id].present?
          current_user.scenarios.find(params[:plan_id])
        elsif params[:plan_name].present?
          current_user.scenarios.new(name: params[:plan_name], horizon: AppSetting.get(:default_horizon))
        else
          render_error(:unprocessable_content, "plan_id or plan_name is required")
        end
      end
    end
  end
end
