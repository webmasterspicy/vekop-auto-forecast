# Forecasting module: plans ("scenarios" in code).
class ScenariosController < ApplicationController
  before_action :load_own_scenario, except: %i[index new create]

  def index
    @active = current_user.scenarios.active.recent.includes(:products)
    @archived = current_user.scenarios.archived.order(archived_at: :desc).includes(:products)
  end

  def show
    authorize @scenario
    @plan = ScenarioPlan.new(@scenario)
    @run = @plan.run
    @pending_run = @scenario.pending_run
    @groups = @scenario.product_groups.includes(:parent).to_a
    @last_upload = @scenario.uploads.first
  end

  def new
    @scenario = current_user.scenarios.new(horizon: AppSetting.get(:default_horizon))
    authorize @scenario
  end

  def create
    @scenario = current_user.scenarios.new(scenario_params)
    authorize @scenario
    if @scenario.save
      redirect_to new_scenario_upload_path(@scenario), notice: "Plan \"#{@scenario.name}\" has been created. Now upload its data."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize @scenario, :update?
  end

  def update
    authorize @scenario
    if @scenario.update(scenario_params)
      redirect_to scenario_path(@scenario), notice: "The plan has been saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    authorize @scenario
    @scenario.destroy
    redirect_to scenarios_path, notice: "Plan \"#{@scenario.name}\" has been deleted."
  end

  def archive
    authorize @scenario
    @scenario.archive!
    redirect_to scenario_path(@scenario), notice: "The plan has been archived. It is now read-only; you can reopen it and copy it any time."
  end

  def new_copy
    authorize @scenario, :copy?
    @copy_name = "#{@scenario.name} (copy #{Date.current.strftime('%Y-%m-%d')})"
  end

  def create_copy
    authorize @scenario, :copy?
    with_data = params[:with_data] == "1"
    copy = ScenarioCopier.new(
      @scenario,
      name: params[:name].presence || "#{@scenario.name} (copy)",
      with_data: with_data,
      with_hierarchy: params[:with_hierarchy] == "1",
      archive_source: params[:archive_source] == "1" && @scenario.active?
    ).call
    target = with_data ? scenario_path(copy) : new_scenario_upload_path(copy)
    redirect_to target, notice: "New plan \"#{copy.name}\" has been created from \"#{@scenario.name}\"."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to copy_scenario_path(@scenario), alert: e.record.errors.full_messages.to_sentence
  end

  private

  def load_own_scenario
    load_scenario(:id)
  end

  def scenario_params
    params.expect(scenario: %i[name description horizon])
  end
end
