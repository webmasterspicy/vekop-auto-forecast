module Api
  module V1
    # GET /api/v1/products?plan_id=12 – products (master data) of a plan.
    class ProductsController < BaseController
      def index
        plan = find_plan
        products = plan.products.includes(:product_group, :unit, :observations)
        render json: products.map { |product|
          {
            code: product.code,
            name: product.name,
            group_code: product.product_group&.code,
            unit: product.unit&.code,
            seasonality: product.seasonality_setting,
            method_setting: product.method_setting,
            history_start: period(product.history_start),
            observations: product.observations.size,
            first_period: period(product.first_period),
            last_period: period(product.last_period)
          }
        }
      end
    end
  end
end
