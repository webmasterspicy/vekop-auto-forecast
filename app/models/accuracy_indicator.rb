module AccuracyIndicator
  LABELS = { green: "Good", amber: "Fair", red: "Poor" }.freeze
  CSS = { green: "success", amber: "warning", red: "danger" }.freeze

  module_function

  def light(accuracy)
    return nil if accuracy.nil?

    value = accuracy.to_f
    green_limit = AppSetting.get(:accuracy_green_below)
    amber_limit = AppSetting.get(:accuracy_amber_below)
    if value < green_limit
      :green
    elsif value <= amber_limit
      :amber
    else
      :red
    end
  end

  def label(light) = light && LABELS[light]

  def css(light)
    light ? CSS[light] : "default"
  end
end
