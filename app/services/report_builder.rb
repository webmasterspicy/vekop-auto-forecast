# Reporting module:
#   KPI – expected aggregate turnover over a user-selected interval, by product,
#         by group and in total, compared with the same interval a year earlier
#   Top lists – rising / falling products by forecast change, top products by
#         volume, worst forecast accuracy
#
# Each month in the interval uses the actual value where there is one and the
# plan value (forecast incl. manual corrections) otherwise.
class ReportBuilder
  TOP_N = 10

  # current / previous are the full sums shown in the table. The change is
  # like-for-like: it only uses products whose previous-year interval is fully
  # covered (comparable_current / comparable_previous), so a product launched
  # a few months ago does not show up as +600%.
  Line = Struct.new(:key, :code, :name, :group, :current, :previous, :actual_months, :plan_months, :result,
                    :comparable_current, :comparable_previous, keyword_init: true) do
    def change_pct
      return nil if comparable_current.nil? || comparable_previous.nil? || comparable_previous.zero?

      ((comparable_current - comparable_previous) / comparable_previous.abs) * 100.0
    end

    def accuracy = result&.accuracy&.to_f
  end

  attr_reader :plan, :from, :to

  def self.default_interval(plan)
    first_forecast = plan.forecast_periods.first || (plan.last_actual_period || Date.current.beginning_of_month) >> 1
    last_forecast = plan.forecast_periods.last || (first_forecast >> (plan.scenario.horizon - 1))
    [first_forecast, last_forecast]
  end

  def initialize(plan, from: nil, to: nil)
    @plan = plan
    default_from, default_to = self.class.default_interval(plan)
    @from = (from || default_from).beginning_of_month
    @to = (to || default_to).beginning_of_month
    @from, @to = @to, @from if @from > @to
  end

  def months = @months ||= month_range(from, to)
  def previous_months = @previous_months ||= months.map { |m| m << 12 }
  def interval_label = "#{from.strftime('%Y-%m')} – #{to.strftime('%Y-%m')}"
  def previous_label = "#{(from << 12).strftime('%Y-%m')} – #{(to << 12).strftime('%Y-%m')}"

  def product_lines
    @product_lines ||= plan.products.map do |product|
      current, actual_months, plan_months = sum_for(product, months)
      previous, prev_actual, prev_plan = sum_for(product, previous_months)
      comparable = current && previous && (prev_actual + prev_plan) == months.size
      Line.new(key: "product-#{product.id}", code: product.code, name: product.name, group: product.product_group,
               current: current, previous: previous, actual_months: actual_months, plan_months: plan_months,
               result: plan.result_for(product),
               comparable_current: comparable ? current : nil, comparable_previous: comparable ? previous : nil)
    end
  end

  def group_lines
    @group_lines ||= plan.scenario.product_groups.includes(:parent).map do |group|
      members = plan.products_in(group)
      lines = product_lines.select { |line| members.any? { |p| p.code == line.code } }
      aggregate_line("group-#{group.id}", group.code, group.parent ? "#{group.name} (in #{group.parent.code})" : group.name, lines)
    end
  end

  def ungrouped_line
    lines = product_lines.select { |line| line.group.nil? }
    lines.any? ? aggregate_line("ungrouped", "–", "Not in a group", lines) : nil
  end

  def total_line = aggregate_line("total", "TOTAL", "All products", product_lines)

  def top_rising = product_lines.select { |l| l.change_pct&.positive? }.sort_by { |l| -l.change_pct }.first(TOP_N)
  def top_falling = product_lines.select { |l| l.change_pct&.negative? }.sort_by(&:change_pct).first(TOP_N)
  def top_volume = product_lines.select(&:current).sort_by { |l| -l.current }.first(TOP_N)
  def worst_accuracy = product_lines.select(&:accuracy).sort_by { |l| -l.accuracy }.first(TOP_N)

  # Monthly totals for the chart: the 12 months before the interval plus the interval.
  def monthly_totals
    range = month_range(from << 12, to)
    totals = plan.aggregate(plan.products)
    actual = range.map { |m| totals[:actual][m] if totals[:actual].key?(m) }
    planned = range.map { |m| totals[:plan][m] if totals[:plan].key?(m) && !totals[:actual].key?(m) }
    # start the plan line at the last actual so the chart reads as one line
    last_actual = actual.rindex { |v| !v.nil? }
    planned[last_actual] = actual[last_actual] if last_actual && planned[(last_actual + 1)..]&.any?
    { periods: range, actual: actual, plan: planned }
  end

  private

  def sum_for(product, periods)
    actuals = plan.actuals_for(product)
    planned = plan.plan_for(product)
    total = nil
    actual_months = 0
    plan_months = 0
    periods.each do |period|
      if actuals.key?(period)
        total = total.to_f + actuals[period]
        actual_months += 1
      elsif !planned[period].nil?
        total = total.to_f + planned[period]
        plan_months += 1
      end
    end
    [total, actual_months, plan_months]
  end

  def aggregate_line(key, code, name, lines)
    sum = ->(values) { values.any? ? values.sum : nil }
    Line.new(key: key, code: code, name: name,
             current: sum.call(lines.filter_map(&:current)),
             previous: sum.call(lines.filter_map(&:previous)),
             comparable_current: sum.call(lines.filter_map(&:comparable_current)),
             comparable_previous: sum.call(lines.filter_map(&:comparable_previous)),
             actual_months: lines.map(&:actual_months).max.to_i, plan_months: lines.map(&:plan_months).max.to_i)
  end

  def month_range(first, last)
    list = []
    month = first
    while month <= last
      list << month
      month = month >> 1
    end
    list
  end
end
