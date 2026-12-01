# Applies manual corrections to a product's plan (full tier):
#
#   set_value    – overwrite one period (blank value clears the override)
#   set_values   – several periods at once (from the table)
#   toggle_break – mark / unmark a trend break at a period
#   set_trend    – the user dragged the trend line of a break segment: the
#                  segment's values are derived from the line (its two end
#                  points become the segment's anchors)
#   reset        – remove every override and break
class PlanEditor
  class Error < StandardError; end

  def initialize(result)
    @result = result
    @values = result.forecast_values.to_a
  end

  def apply(params)
    op = params[:op].to_s
    ForecastValue.transaction do
      case op
      when "set_value" then set_value(params[:period], params[:value])
      when "set_values" then Array(params[:values]).each { |item| set_value(item[:period], item[:value]) }
      when "toggle_break" then toggle_break(params[:period])
      when "set_trend" then set_trend(params[:period], params[:start_value], params[:end_value])
      when "reset" then reset
      else raise Error, "Unknown operation \"#{op}\""
      end
    end
    @result.forecast_values.reset
    @result
  end

  private

  def find(period)
    date = SeriesValidator.parse_period(period.to_s[0, 7])
    value = @values.find { |v| v.period == date }
    raise Error, "Period #{period} is not part of the forecast horizon" unless value

    value
  end

  def number(raw)
    return nil if raw.to_s.strip.empty?

    SeriesValidator.parse_number(raw) || raise(Error, "\"#{raw}\" is not a number")
  end

  def set_value(period, raw)
    find(period).update!(user_value: number(raw))
  end

  def toggle_break(period)
    value = find(period)
    value.update!(is_break: !value.is_break)
  end

  # The segment starts at `period`. Dragging the trend line of the plan before
  # any break ("set the trend lines manually") arrives here without a break;
  # one is created at that month so the line takes over from there.
  def set_trend(period, start_raw, end_raw)
    start = find(period)
    start.update!(is_break: true) unless start.is_break

    from = @values.index(start)
    next_break = @values.each_index.find { |i| i > from && @values[i].is_break }
    to = (next_break || @values.size) - 1
    start_trend = number(start_raw)
    end_trend = number(end_raw)
    raise Error, "Both ends of the trend line are needed" if start_trend.nil? || end_trend.nil?

    calculator = PlanCalculator.new(@result)
    @values[from..to].each { |v| v.update!(user_value: nil) }
    @values[from].update!(user_value: (start_trend * calculator.seasonal_index_for(@values[from].period)).round(4))
    @values[to].update!(user_value: (end_trend * calculator.seasonal_index_for(@values[to].period)).round(4)) if to > from
  end

  def reset
    ForecastValue.where(forecast_result_id: @result.id).update_all(user_value: nil, is_break: false)
  end
end
