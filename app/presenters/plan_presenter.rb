# JSON for the graphical planner: actual history, engine forecast, plan values,
# trend breaks and the trend line of every break segment.
class PlanPresenter
  def initialize(product, result)
    @product = product
    @result = result
    @calculator = PlanCalculator.new(result)
  end

  def as_json(*)
    rows = @calculator.rows
    history = @product.observations.to_a
    {
      product: { id: @product.id, code: @product.code, name: @product.name },
      status: @result.status,
      method: @result.method_label,
      history: history.map { |o| { period: o.period.strftime("%Y-%m"), value: o.value.to_f.round(4), interpolated: o.interpolated } },
      forecast: rows.map do |row|
        {
          period: row.period.strftime("%Y-%m"),
          engine: row.engine_value&.round(4),
          user: row.user_value&.round(4),
          plan: row.plan_value&.round(4),
          trend: row.trend_value&.round(4),
          is_break: row.is_break,
          segment: row.segment
        }
      end,
      segments: @calculator.segments.each_with_index.map do |segment, n|
        from = segment["from"]
        to = segment["to"]
        {
          index: n,
          from: rows[from].period.strftime("%Y-%m"),
          to: rows[to].period.strftime("%Y-%m"),
          is_break: rows[from].is_break,
          start_trend: segment["slope"] && (segment["intercept"] + segment["slope"] * from).round(4),
          end_trend: segment["slope"] && (segment["intercept"] + segment["slope"] * to).round(4)
        }
      end,
      lead_trend: lead_trend_json(rows),
      seasonal_indices: @result.adjustment_indices,
      totals: { plan: rows.filter_map(&:plan_value).sum.round(2), engine: rows.filter_map(&:engine_value).sum.round(2) }
    }
  end

  private

  def lead_trend_json(rows)
    lead = @calculator.lead_trend
    return nil unless lead

    from = lead["from"]
    to = lead["to"]
    {
      from: rows[from].period.strftime("%Y-%m"),
      to: rows[to].period.strftime("%Y-%m"),
      start_trend: (lead["intercept"] + lead["slope"] * from).round(4),
      end_trend: (lead["intercept"] + lead["slope"] * to).round(4)
    }
  end
end
