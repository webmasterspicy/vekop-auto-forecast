# Starting a forecast run (queued on Sidekiq) and following its progress.
class ForecastRunsController < ApplicationController
  before_action -> { load_scenario }

  def create
    authorize @scenario, :run_forecast?
    if @scenario.products.none?
      return redirect_to scenario_path(@scenario), alert: "Upload data before running the forecast."
    end
    if (pending = @scenario.pending_run)
      return redirect_to scenario_forecast_run_path(@scenario, pending), notice: "A forecast is already running for this plan."
    end

    horizon = params[:horizon].to_i
    max = AppSetting.get(:max_horizon)
    unless (1..max).cover?(horizon)
      return redirect_to scenario_path(@scenario), alert: "The horizon must be between 1 and #{max} months."
    end

    @scenario.update!(horizon: horizon)
    run = ForecastRunJob.enqueue(scenario: @scenario, user: current_user, horizon: horizon)
    redirect_to scenario_forecast_run_path(@scenario, run)
  end

  def show
    authorize @scenario, :show?
    @run = @scenario.forecast_runs.find(params[:id])
    respond_to do |format|
      format.html
      format.json { render json: @run.as_status_json.merge(redirect_to: (scenario_path(@scenario) if @run.finished?)) }
    end
  end
end
