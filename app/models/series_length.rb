# Length categories of a monthly series (application section 8.2 C):
#   n < 3        no automatic forecast, manual planning
#   3 <= n < 12  exponential smoothing
#   12 <= n <= 24 exponential smoothing and trend on the moving average
#   n > 24       "regular" forecast (decomposition, Holt-Winters, ...)
module SeriesLength
  LABELS = {
    too_short: "Too short (< 3) – manual planning",
    short: "Short (3–11)",
    medium: "Medium (12–24)",
    long: "Long (> 24)"
  }.freeze

  module_function

  def category(n)
    if n < 3 then :too_short
    elsif n < 12 then :short
    elsif n <= 24 then :medium
    else :long
    end
  end

  def label(category) = LABELS.fetch(category.to_sym)
end
