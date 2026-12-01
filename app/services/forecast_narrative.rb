# Plain-language explanation of one product's forecast, so the result is
# "accurate and easy to interpret" (application section 12) for users without
# statistical training.
class ForecastNarrative
  QUALITY = { green: "a good result", amber: "a fair result", red: "a poor result – treat the forecast with care" }.freeze

  def initialize(product, result, calculator, currency: AppSetting.get(:currency))
    @product = product
    @result = result
    @calculator = calculator
    @currency = currency
    @actuals = product.observations.to_h { |o| [o.period, o.value.to_f] }
  end

  def sentences
    return [] if @result.nil?

    list = []
    list << plan_sentence
    list << method_sentence
    list << seasonality_sentence
    list << range_sentence
    list << corrections_sentence
    list << history_sentence
    list.compact
  end

  private

  def rows = @calculator.rows

  def fmt(value)
    ActiveSupport::NumberHelper.number_to_rounded(value, precision: value.abs >= 1000 ? 0 : 1, delimiter: ",",
                                                         strip_insignificant_zeros: true)
  end
  def pct(value) = "#{value.positive? ? '+' : ''}#{value.round(1)}%"
  def period(date) = date.strftime("%Y-%m")

  def plan_values = rows.filter_map(&:plan_value)

  def plan_sentence
    if @result.manual_required?
      months = @result.observations_count
      text = "This product has only #{months} month#{'s' unless months == 1} of actuals – too few for an automatic " \
             "forecast – so its plan is entered by hand."
      text += plan_values.any? ? " The plan entered so far totals #{fmt(plan_values.sum)} #{@currency}." : " No plan values have been entered yet."
      return text
    end
    return nil if plan_values.empty?

    total = plan_values.sum
    text = "For the next #{rows.size} months (#{period(rows.first.period)} – #{period(rows.last.period)}) the plan " \
           "expects #{fmt(total)} #{@currency}"
    previous = rows.map { |row| @actuals[row.period << 12] }
    if previous.all? && previous.sum.nonzero?
      text += ", #{pct((total - previous.sum) / previous.sum.abs * 100)} compared with the same months a year earlier " \
              "(#{fmt(previous.sum)})."
    else
      text += "."
    end
    text
  end

  def method_sentence
    return nil if @result.manual_required?

    eligible = @result.candidates.count { |c| c[:eligible] }
    quality = QUALITY[@result.traffic_light]
    error = "#{@result.accuracy.to_f.round(1)}% #{@result.accuracy_metric}"
    case @result.method_source
    when "user"
      best = @result.candidates.select { |c| c[:eligible] && c[:score] }.min_by { |c| c[:score] }
      text = "The forecast uses #{@result.method_label}, as fixed in the forecast settings. Predicting the last " \
             "#{@result.holdout} months from the earlier data it was off by #{error} (#{quality})."
      if best && best[:method] != @result.method
        text += " The most accurate method would have been #{best[:label]} (#{best[:score].round(1)}%)."
      end
      text
    when "fallback"
      "#{@result.method_note} It uses #{@result.method_label}, off by #{error} on the last #{@result.holdout} months (#{quality})."
    else
      "The forecast uses #{@result.method_label}: of the #{eligible} methods tried, it predicted the last " \
        "#{@result.holdout} months of history best, off by #{error} on average – #{quality}."
    end
  end

  def seasonality_sentence
    if @result.seasonal? && @result.seasonal_indices.is_a?(Array) && @result.seasonal_indices.size == 12
      indices = @result.seasonal_indices.map(&:to_f)
      high = indices.each_with_index.max_by(&:first)
      low = indices.each_with_index.min_by(&:first)
      source = @result.seasonality_source == "user" ? "as set in the forecast settings" : "detected from the data"
      "Demand is seasonal (#{source}): the strongest month is #{Date::MONTHNAMES[high[1] + 1]} " \
        "(#{((high[0] - 1) * 100).round}% above an average month), the weakest #{Date::MONTHNAMES[low[1] + 1]} " \
        "(#{((1 - low[0]) * 100).round}% below)."
    elsif @result.seasonality_source == "not_tested" && !@result.manual_required?
      "The series is shorter than 24 months, so it is not tested for seasonality; no seasonal pattern is applied."
    elsif !@result.manual_required?
      "No regular seasonal pattern is applied."
    end
  end

  def range_sentence
    points = rows.select(&:plan_value)
    return nil if points.size < 2

    high = points.max_by(&:plan_value)
    low = points.min_by(&:plan_value)
    return "The plan is flat at #{fmt(high.plan_value)} a month." if (high.plan_value - low.plan_value).abs < 1e-9

    "Month by month the plan ranges from #{fmt(low.plan_value)} (#{period(low.period)}) to " \
      "#{fmt(high.plan_value)} (#{period(high.period)})."
  end

  def corrections_sentence
    corrected = rows.select { |row| row.user_value || row.is_break }
    return nil if corrected.empty? || @result.manual_required?

    engine = rows.filter_map(&:engine_value).sum
    delta = plan_values.sum - engine
    breaks = rows.select(&:is_break).map { |row| period(row.period) }
    text = "Your corrections change the plan by #{delta.positive? ? '+' : ''}#{fmt(delta)} " \
           "(#{pct(engine.nonzero? ? delta / engine.abs * 100 : 0)}) compared with the engine forecast"
    text += breaks.any? ? ", with a trend break from #{breaks.to_sentence}." : "."
    text
  end

  def history_sentence
    return nil unless @result.history_start

    "Actuals before #{period(@result.history_start)} are ignored, as set in the forecast settings."
  end
end
