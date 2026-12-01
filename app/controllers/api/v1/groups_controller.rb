module Api
  module V1
    class GroupsController < BaseController
      def index
        plan = find_plan
        groups = plan.product_groups.includes(:parent, :products)
        out = []
        groups.each do |group|
          out << {
            code: group.code,
            name: group.name,
            parent_code: group.parent&.code,
            seasonality: group.seasonality_setting,
            product_codes: group.products.map(&:code)
          }
        end
        render json: out
      end
    end
  end
end
