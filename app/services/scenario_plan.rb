# Read model over a plan's latest forecast run: actuals and plan values per
# product and period, and bottom-up aggregation for product groups and the
# whole plan (group forecast = sum of its members' forecasts).
class ScenarioPlan
  attr_reader :scenario, :run

  def initialize(scenario, run: scenario.latest_run)
    @scenario = scenario
    @run = run
    @calculators = {}
  end

  def products
    @products ||= scenario.products.includes(:product_group, :unit).to_a
  end

  def results_by_product
    @results_by_product ||=
      if run
        run.forecast_results.includes(:forecast_values).index_by(&:product_id)
      else
        {}
      end
  end

  def result_for(product) = results_by_product[product.id]

  def calculator(product)
    result = result_for(product)
    return nil unless result

    @calculators[product.id] ||= PlanCalculator.new(result)
  end

  def actuals
    @actuals ||= Observation.where(product_id: products.map(&:id)).order(:period)
                            .pluck(:product_id, :period, :value)
                            .each_with_object(Hash.new { |h, k| h[k] = {} }) { |(pid, period, value), acc| acc[pid][period] = value.to_f }
  end

  def actuals_for(product) = actuals[product.id]

  def plan_for(product)
    calculator(product)&.plan_by_period || {}
  end

  def engine_for(product)
    calculator(product)&.rows&.to_h { |row| [row.period, row.engine_value] } || {}
  end

  # Actual if there is one, otherwise the plan value.
  def value_at(product, period)
    actuals_for(product)[period] || plan_for(product)[period]
  end

  def first_period = actuals.values.flat_map(&:keys).min
  def last_actual_period = actuals.values.flat_map(&:keys).max

  def last_plan_period
    products.filter_map { |p| plan_for(p).keys.max }.max
  end

  def forecast_periods
    products.flat_map { |p| plan_for(p).keys }.uniq.sort
  end

  # Sums over a set of products: { periods:, actual: {period => sum}, plan: {...}, engine: {...} }
  def aggregate(product_list)
    actual = {}
    plan = {}
    engine = {}
    add = ->(sums, period, value) { sums[period] = sums.fetch(period, 0.0) + value unless value.nil? }
    product_list.each do |product|
      actuals_for(product).each { |period, value| add.call(actual, period, value) }
      plan_for(product).each { |period, value| add.call(plan, period, value) }
      engine_for(product).each { |period, value| add.call(engine, period, value) }
    end
    { periods: (actual.keys + plan.keys).uniq.sort, actual: actual, plan: plan, engine: engine }
  end

  def products_in(group)
    ids = [group.id] + scenario.product_groups.select { |g| g.parent_id == group.id }.map(&:id)
    products.select { |p| ids.include?(p.product_group_id) }
  end
end
