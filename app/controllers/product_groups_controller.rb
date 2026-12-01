# Product hierarchy (full tier): groups, manual assignment of products, group
# seasonal settings and the aggregated (bottom-up) group forecast.
class ProductGroupsController < ApplicationController
  before_action -> { load_scenario }
  before_action :load_group, only: %i[show edit update destroy seasonality]

  def index
    authorize @scenario, :show?
    @groups = @scenario.product_groups.includes(:parent, :children).to_a
    @products = @scenario.products.includes(:product_group).to_a
  end

  def show
    authorize @scenario, :show?
    @plan = ScenarioPlan.new(@scenario)
    @members = @plan.products_in(@group)
    @series = @plan.aggregate(@members)
  end

  def new
    authorize @scenario, :manage_hierarchy?
    @group = @scenario.product_groups.new
  end

  def create
    authorize @scenario, :manage_hierarchy?
    @group = @scenario.product_groups.new(group_params)
    if @group.save
      redirect_to scenario_product_groups_path(@scenario), notice: "Group #{@group.code} has been created."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize @scenario, :manage_hierarchy?
  end

  def update
    authorize @scenario, :manage_hierarchy?
    if @group.update(group_params)
      redirect_to scenario_product_groups_path(@scenario), notice: "Group #{@group.code} has been saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    authorize @scenario, :manage_hierarchy?
    @group.destroy
    redirect_to scenario_product_groups_path(@scenario), notice: "Group #{@group.code} has been deleted; its products are now ungrouped."
  end

  # Manual assignment of products to groups (one form for the whole table).
  def assign
    authorize @scenario, :manage_hierarchy?
    group_ids = @scenario.product_groups.ids
    assignments = params.fetch(:assignments, {}).permit!.to_h
    Product.transaction do
      @scenario.products.where(id: assignments.keys).find_each do |product|
        group_id = assignments[product.id.to_s].presence&.to_i
        next if group_id && !group_ids.include?(group_id)

        product.update!(product_group_id: group_id)
      end
    end
    redirect_to scenario_product_groups_path(@scenario), notice: "Product assignments have been saved. Run the forecast again to refresh the group totals."
  end

  def seasonality
    authorize @scenario, :adjust_seasonality?
    SeasonalitySettingsForm.new(@group, params).save!
    redirect_to scenario_product_group_path(@scenario, @group),
                notice: "Seasonal settings of group #{@group.code} have been saved. They apply to its products at the next forecast run."
  rescue SeasonalitySettingsForm::Invalid => e
    redirect_to scenario_product_group_path(@scenario, @group, anchor: "seasonality"), alert: e.message
  end

  private

  def load_group
    @group = @scenario.product_groups.find(params[:id])
  end

  def group_params
    permitted = params.expect(product_group: %i[code name parent_id])
    permitted[:parent_id] = nil if permitted[:parent_id].present? && !@scenario.product_groups.exists?(id: permitted[:parent_id])
    permitted
  end
end
