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

  # Plan comparison: two of the user's plans (active or archived) side by
  # side over one interval, as HTML, CSV and Excel. Without a second plan it
  # shows the plan picker.
  def compare
    @scenarios = current_user.scenarios.order(status: :asc, updated_at: :desc)
    @scenario_a = compared_scenario(:a)
    @scenario_b = compared_scenario(:b)
    if @scenario_a && @scenario_a == @scenario_b
      flash.now[:warning] = "Choose two different plans to compare."
      @scenario_b = nil
    end
    return compare_picker unless @scenario_a && @scenario_b

    @comparison = PlanComparison.new(ScenarioPlan.new(@scenario_a), ScenarioPlan.new(@scenario_b),
                                     from: month_param(:from), to: month_param(:to))
    @currency = AppSetting.get(:currency)

    respond_to do |format|
      format.html
      format.csv do
        send_data Exporters.comparison_csv(@comparison), filename: comparison_export_name("csv"), type: "text/csv"
      end
      format.xlsx do
        send_data Exporters.comparison_xlsx(@comparison), filename: comparison_export_name("xlsx"),
                                                          type: Mime[:xlsx].to_s
      end
    end
  end

  private

  def month_param(key) = SeriesValidator.parse_period(params[key])

  def export_name(kind, ext)
    "#{@scenario.name.parameterize}-#{kind}-#{@report.from.strftime('%Y%m')}-#{@report.to.strftime('%Y%m')}.#{ext}"
  end

  # Both compared plans are looked up through the signed-in user's own plans.
  def compared_scenario(key)
    return nil if params[key].blank?

    current_user.scenarios.find(params[key]).tap { |scenario| authorize scenario, :show? }
  end

  def compare_picker
    respond_to do |format|
      format.html { render :compare }
      format.any { redirect_to plan_comparison_path(a: @scenario_a) }
    end
  end

  def comparison_export_name(ext)
    "compare-#{@scenario_a.name.parameterize}-vs-#{@scenario_b.name.parameterize}-" \
      "#{@comparison.from.strftime('%Y%m')}-#{@comparison.to.strftime('%Y%m')}.#{ext}"
  end
end
