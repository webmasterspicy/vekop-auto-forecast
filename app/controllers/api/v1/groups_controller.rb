module Api
  module V1
    # GET /api/v1/groups?plan_id=12 – product groups and the hierarchy.
    class GroupsController < BaseController
      def index
        plan = find_plan
        groups = plan.product_groups.includes(:parent, :products)
        render json: groups.map { |group|
          {
            code: group.code,
            name: group.name,
            parent_code: group.parent&.code,
            seasonality: group.seasonality_setting,
            product_codes: group.products.map(&:code)
          }
        }
      end
    end
  end
end
