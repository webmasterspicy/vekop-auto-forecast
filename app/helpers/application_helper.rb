module ApplicationHelper
  def nav_item(label, path, active: false, icon: nil)
    content_tag(:li, class: ("active" if active)) do
      link_to(path) { safe_join([icon ? glyph(icon) : nil, " ", label].compact) }
    end
  end

  def glyph(name, title: nil)
    content_tag(:span, "", class: "glyphicon glyphicon-#{name}", title: title, "aria-hidden": true)
  end

  def flash_class(type)
    { "notice" => "success", "alert" => "danger", "warning" => "warning", "info" => "info" }.fetch(type.to_s, "info")
  end

  def breadcrumb(*items)
    content_for :breadcrumbs do
      safe_join(items.each_with_index.map do |(label, path), index|
        last = index == items.size - 1
        content_tag(:li, last || path.nil? ? label : link_to(label, path), class: ("active" if last))
      end)
    end
  end

  def tier_badge(user)
    if user.full?
      css = "label-success"
    else
      css = "label-default"
    end
    content_tag(:span, user.tier.upcase, class: "label #{css}")
  end

  def role_badge(user)
    if user.admin?
      content_tag(:span, "ADMIN", class: "label label-danger")
    else
      content_tag(:span, "user", class: "label label-default")
    end
  end

  def scenario_status_label(scenario)
    if scenario.archived?
      content_tag(:span, "Archived", class: "label label-default", title: "Read-only")
    else
      content_tag(:span, "Active", class: "label label-primary")
    end
  end

  def run_status_label(run)
    css = { "queued" => "default", "running" => "info", "finished" => "success", "failed" => "danger" }.fetch(run.status)
    content_tag(:span, run.status.capitalize, class: "label label-#{css}")
  end

  def accuracy_badge(result, show_metric: true)
    return content_tag(:span, "manual planning", class: "label label-warning") if result.nil? || result.manual_required?

    light = result.traffic_light
    text = "#{number_with_precision(result.accuracy, precision: 1)}%"
    text += " #{result.accuracy_metric}" if show_metric
    content_tag(:span, class: "nowrap", title: "Hold-out #{result.accuracy_metric}: #{AccuracyIndicator.label(light)}") do
      safe_join([content_tag(:span, "", class: "light light-#{light || 'none'}"), text])
    end
  end

  def length_category_label(category)
    css = { too_short: "danger", short: "warning", medium: "info", long: "success" }.fetch(category.to_sym)
    content_tag(:span, SeriesLength.label(category), class: "label label-#{css} label-category")
  end

  def fmt_value(value, precision: nil)
    return "" if value.nil?

    value = value.to_f
    if precision.nil?
      precision = value.abs >= 1000 ? 0 : 2
    end
    number_with_precision(value, precision: precision, delimiter: ",")
  end

  def fmt_percent(value)
    return "–" if value.nil?

    if value.positive?
      css = "text-success"
    elsif value.negative?
      css = "text-danger"
    else
      css = ""
    end
    sign = value.positive? ? "+" : ""
    content_tag(:span, "#{sign}#{number_with_precision(value, precision: 1)}%", class: css)
  end

  def method_source_label(result)
    case result.method_source
    when "user" then content_tag(:span, "set by you", class: "label label-info")
    when "fallback" then content_tag(:span, "fallback", class: "label label-warning", title: result.method_note)
    else content_tag(:span, "automatic", class: "label label-default")
    end
  end

  # "lag-12 autocorrelation 0.79 (> 0.3); index spread ±31.8% (> ±5%)"
  def seasonality_test_summary(test)
    return nil if test.blank?

    t = test.to_h.with_indifferent_access
    parts = []
    if t[:acf12]
      parts << "lag-12 autocorrelation #{number_with_precision(t[:acf12], precision: 2)} " \
               "(seasonal above #{t[:acf12_threshold] || 0.3})"
    end
    if t[:index_spread]
      parts << "index spread ±#{number_with_precision(t[:index_spread].to_f * 100, precision: 1)}% " \
               "(seasonal above ±#{((t[:index_spread_threshold] || 0.05).to_f * 100).round}%)"
    end
    parts << t[:note].to_s.sub(/\Anote:\s*/i, "") if parts.empty? && t[:note]
    parts.join("; ")
  end

  def period_label(date) = date&.strftime("%Y-%m")

  def month_name(month) = Date::ABBR_MONTHNAMES[month]

  def yes_no(value) = value ? "Yes" : "No"
end
