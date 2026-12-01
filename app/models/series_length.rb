module SeriesLength
  LABELS = {
    too_short: "Too short (< 3) – manual planning",
    short: "Short (3–11)",
    medium: "Medium (12–24)",
    long: "Long (> 24)"
  }.freeze

  module_function

  # < 3 is manual, < 12 short, <= 24 medium, anything longer is long
  def category(n)
    if n < 3
      :too_short
    elsif n < 12
      :short
    elsif n <= 24
      :medium
    else
      :long
    end
  end

  def label(category) = LABELS.fetch(category.to_sym)
end
