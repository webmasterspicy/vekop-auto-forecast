# Exports: plan data (CSV), raw data in the upload format (CSV) and the
# forecast table (Excel). Charts are exported to PNG/PDF in the browser.
class ExportsController < ApplicationController
  before_action -> { load_scenario }
  before_action -> { authorize @scenario, :export? }

  def plan
    plan = ScenarioPlan.new(@scenario)
    send_data Exporters.plan_csv(plan), filename: name("plan", "csv"), type: "text/csv"
  end

  def raw
    send_data Exporters.raw_csv(@scenario), filename: name("raw-data", "csv"), type: "text/csv"
  end

  def forecast
    plan = ScenarioPlan.new(@scenario)
    send_data Exporters.forecast_xlsx(plan), filename: name("forecast", "xlsx"), type: Mime[:xlsx].to_s
  end

  private

  def name(kind, ext) = "#{@scenario.name.parameterize}-#{kind}-#{Date.current.strftime('%Y%m%d')}.#{ext}"
end
