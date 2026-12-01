# Turns one product's forecast result (engine values + the user's overrides and
# trend breaks) into the plan the user sees, using ForecastEngine::Adjustment.
#
# Plan value = the engine forecast, except where the user overrode a value or
# where a trend break re-fits the line through the user's anchor points.
class PlanCalculator
  Row = Struct.new(:index, :period, :engine_value, :user_value, :is_break, :plan_value, :trend_value,
                   :segment, keyword_init: true)

  attr_reader :result

  def initialize(result)
    @result = result
  end

  def values = @values ||= result.forecast_values.to_a

  def rows
    @rows ||= begin
      trend = trend_by_index
      segment_of = segment_index
      values.each_with_index.map do |value, index|
        Row.new(index: index, period: value.period, engine_value: value.engine_value&.to_f,
                user_value: value.user_value&.to_f, is_break: value.is_break,
                plan_value: adjustment[:values][index], trend_value: trend[index], segment: segment_of[index])
      end
    end
  end

  def segments = adjustment[:segments]

  def plan_by_period = rows.to_h { |row| [row.period, row.plan_value] }

  def seasonal_index_for(period)
    indices = result.adjustment_indices
    indices ? indices[period.month - 1] : 1.0
  end

  private

  def adjustment
    @adjustment ||= begin
      if values.empty?
        { values: [], segments: [] }
      else
        overrides = {}
        values.each_with_index { |v, i| overrides[i] = v.user_value.to_f unless v.user_value.nil? }
        breaks = values.each_index.select { |i| values[i].is_break }
        ForecastEngine::Adjustment.apply(
          base: values.map { |v| v.engine_value&.to_f },
          start_month: values.first.period.month,
          overrides: overrides,
          breaks: breaks,
          seasonal_indices: result.adjustment_indices
        )
      end
    end
  end

  def trend_by_index
    trend = {}
    segments.each do |segment|
      next if segment["slope"].nil? || segment["intercept"].nil?

      (segment["from"]..segment["to"]).each { |i| trend[i] = segment["intercept"] + segment["slope"] * i }
    end
    trend
  end

  def segment_index
    map = {}
    segments.each_with_index { |segment, n| (segment["from"]..segment["to"]).each { |i| map[i] = n } }
    map
  end
end
