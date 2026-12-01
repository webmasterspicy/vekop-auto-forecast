# Reporting module: plan comparison. Two plans (scenarios) of the same user
# side by side over one month interval: in total, by product group (matched
# by group code) and by product (matched by product code), with the
# difference B − A. Products and groups that exist in only one plan are
# listed too and count as zero in the other plan.
#
# The interval sums come from ReportBuilder and the monthly totals from
# ScenarioPlan#value_at, so each month uses the actual value where there is
# one and the plan value (forecast incl. manual corrections) otherwise.
class PlanComparison
  # a / b: the ReportBuilder::Line of plan A / B, or nil when that plan has
  # no product or group with this code.
  Line = Struct.new(:key, :code, :a, :b, keyword_init: true) do
    def name = a&.name || b&.name
    # plan B's name when it differs from plan A's
    def name_b = (b.name if a && b && a.name != b.name)
    def value_a = a&.current
    def value_b = b&.current
    def in_a? = !a.nil?
    def in_b? = !b.nil?

    # :a or :b when the product or group is only in that plan
    def only_in
      return nil if in_a? == in_b?

      in_a? ? :a : :b
    end

    # B − A. A plan without the product (or without values in the interval)
    # counts as zero.
    def difference
      return nil if value_a.nil? && value_b.nil?

      value_b.to_f - value_a.to_f
    end

    # Relative to plan A; only when both plans have a value and A's is not zero.
    def difference_pct
      return nil if value_a.nil? || value_b.nil? || value_a.zero?

      (value_b - value_a) / value_a.abs * 100.0
    end
  end

  UNGROUPED_CODE = "–".freeze

  attr_reader :plan_a, :plan_b, :from, :to, :interval_basis

  # Default interval: the months both plans forecast. Without a common month
  # it falls back to plan A's forecast months, then plan B's, and for plans
  # without any forecast to the months after plan A's last actual
  # (ReportBuilder.default_interval). Returns [from, to, basis].
  def self.default_interval(plan_a, plan_b)
    periods_a = plan_a.forecast_periods
    periods_b = plan_b.forecast_periods
    if periods_a.any? && periods_b.any?
      from = [periods_a.first, periods_b.first].max
      to = [periods_a.last, periods_b.last].min
      return [from, to, :common] if from <= to
    end
    return [periods_a.first, periods_a.last, :plan_a] if periods_a.any?
    return [periods_b.first, periods_b.last, :plan_b] if periods_b.any?

    [*ReportBuilder.default_interval(plan_a), :no_forecast]
  end

  # plan_a, plan_b: ScenarioPlan
  def initialize(plan_a, plan_b, from: nil, to: nil)
    @plan_a = plan_a
    @plan_b = plan_b
    default_from, default_to, basis = self.class.default_interval(plan_a, plan_b)
    @interval_basis = from || to ? :user : basis
    @from = (from || default_from).beginning_of_month
    @to = (to || default_to).beginning_of_month
    @from, @to = @to, @from if @from > @to
  end

  def scenario_a = plan_a.scenario
  def scenario_b = plan_b.scenario

  def report_a = @report_a ||= ReportBuilder.new(plan_a, from: from, to: to)
  def report_b = @report_b ||= ReportBuilder.new(plan_b, from: from, to: to)

  def months = report_a.months
  def interval_label = report_a.interval_label

  def total_line
    @total_line ||= Line.new(key: "total", code: "TOTAL", a: report_a.total_line, b: report_b.total_line)
  end

  def group_lines
    @group_lines ||= match("group", group_report_lines(report_a), group_report_lines(report_b))
  end

  def product_lines
    @product_lines ||= match("product", report_a.product_lines, report_b.product_lines)
  end

  def only_in_a = product_lines.select { |line| line.only_in == :a }
  def only_in_b = product_lines.select { |line| line.only_in == :b }

  # Monthly totals of both plans over the interval, for the chart and the
  # exports: { periods: [Date], a: [Float|nil], b: [Float|nil] }.
  def monthly_totals
    @monthly_totals ||= { periods: months, a: months.map { |m| month_total(plan_a, m) },
                          b: months.map { |m| month_total(plan_b, m) } }
  end

  private

  def group_report_lines(report)
    report.group_lines + [report.ungrouped_line].compact
  end

  # Pairs the lines of both plans by code. Codes are sorted, with the
  # "not in a group" line last.
  def match(level, lines_a, lines_b)
    by_a = lines_a.index_by(&:code)
    by_b = lines_b.index_by(&:code)
    codes = (by_a.keys | by_b.keys).sort_by { |code| [code == UNGROUPED_CODE ? 1 : 0, code] }
    codes.map { |code| Line.new(key: "#{level}-#{code}", code: code, a: by_a[code], b: by_b[code]) }
  end

  def month_total(plan, month)
    values = plan.products.filter_map { |product| plan.value_at(product, month) }
    values.any? ? values.sum : nil
  end
end
