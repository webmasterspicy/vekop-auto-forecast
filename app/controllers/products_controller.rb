class ProductsController < ApplicationController
  before_action -> { load_scenario }
  before_action :load_product, except: %i[new create]

  # add a product by hand, e.g. a brand new one with no sales history yet
  def new
    authorize @scenario, :create_product?
    @product = @scenario.products.new
  end

  def create
    authorize @scenario, :create_product?
    @product = @scenario.products.new(params.expect(product: %i[code name product_group_id unit_id]))
    @product.product_group = nil unless current_user.full? && @scenario.product_groups.exists?(id: @product.product_group_id)
    @product.unit = nil unless Unit.exists?(id: @product.unit_id)
    if @product.save
      redirect_to scenario_product_observations_path(@scenario, @product),
                  notice: "Product #{@product.code} has been added. Enter its actuals below (or leave them empty and plan it by hand), then run the forecast."
    else
      render :new, status: :unprocessable_content
    end
  end

  def show
    authorize @scenario, :show?
    @result = @scenario.result_for(@product)
    @calculator = @result && PlanCalculator.new(@result)
    @can_edit = policy(@scenario).correct_plan?
    @can_season = policy(@scenario).adjust_seasonality?
    @groups = @scenario.product_groups.to_a
  end

  def update
    authorize @scenario, :manage_hierarchy?
    attrs = params.expect(product: %i[name product_group_id unit_id])
    attrs[:product_group_id] = nil unless @scenario.product_groups.exists?(id: attrs[:product_group_id])
    attrs[:unit_id] = nil unless Unit.exists?(id: attrs[:unit_id])
    if @product.update(attrs)
      redirect_to scenario_product_path(@scenario, @product), notice: "Product has been saved."
    else
      redirect_to scenario_product_path(@scenario, @product), alert: @product.errors.full_messages.to_sentence
    end
  end

  def seasonality
    authorize @scenario, :adjust_seasonality?
    SeasonalitySettingsForm.new(@product, params).save!
    redirect_to scenario_product_path(@scenario, @product, anchor: "seasonality"),
                notice: "Seasonal settings have been saved. They are used at the next forecast run."
  rescue SeasonalitySettingsForm::Invalid => e
    redirect_to scenario_product_path(@scenario, @product, anchor: "seasonality"), alert: e.message
  end

  # plan data for the chart and the table
  def plan
    authorize @scenario, :show?
    result = @scenario.result_for(@product)
    return render(json: { error: "No forecast yet" }, status: :not_found) unless result

    render json: PlanPresenter.new(@product, result).as_json
  end

  def update_plan
    authorize @scenario, :correct_plan?
    result = @scenario.result_for(@product)
    return render(json: { error: "Run the forecast first" }, status: :unprocessable_content) unless result

    edit = params.slice(:op, :period, :value, :start_value, :end_value, :values)
                 .permit(:op, :period, :value, :start_value, :end_value, values: %i[period value])
    Rails.logger.debug([edit.to_h, "edit"].inspect)
    PlanEditor.new(result).apply(edit)
    render json: PlanPresenter.new(@product, result.reload).as_json
  rescue PlanEditor::Error => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  private

  def load_product
    @product = @scenario.products.find(params[:id])
  end
end
