# Traffic light shown with every forecast (green < 10%, amber 10–25%,
# red > 25% by default; the limits are master data in the admin area).
module AccuracyIndicator
  LABELS = { green: "Good", amber: "Fair", red: "Poor" }.freeze
  CSS = { green: "success", amber: "warning", red: "danger" }.freeze

  module_function

  def light(accuracy)
    return nil if accuracy.nil?

    value = accuracy.to_f
    if value < AppSetting.get(:accuracy_green_below) then :green
    elsif value <= AppSetting.get(:accuracy_amber_below) then :amber
    else :red
    end
  end

  def label(light) = light && LABELS[light]
  def css(light) = light ? CSS[light] : "default"
end
