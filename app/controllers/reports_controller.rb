# Reporting module: KPI (expected turnover over an interval) and top lists,
# as HTML, CSV and Excel.
class ReportsController < ApplicationController
  def index
    @scenarios = current_user.scenarios.order(status: :asc, updated_at: :desc).includes(:products)
  end

  def show
    load_scenario
    authorize @scenario, :show?
    @plan = ScenarioPlan.new(@scenario)
    @report = ReportBuilder.new(@plan, from: month_param(:from), to: month_param(:to))
    @currency = AppSetting.get(:currency)

    respond_to do |format|
      format.html
      format.csv do
        send_data Exporters.report_csv(@report), filename: export_name("report", "csv"), type: "text/csv"
      end
      format.xlsx do
        send_data Exporters.report_xlsx(@report), filename: export_name("report", "xlsx"),
                                                  type: Mime[:xlsx].to_s
      end
    end
  end

  private

  def month_param(key) = SeriesValidator.parse_period(params[key])

  def export_name(kind, ext)
    "#{@scenario.name.parameterize}-#{kind}-#{@report.from.strftime('%Y%m')}-#{@report.to.strftime('%Y%m')}.#{ext}"
  end
end
