require "csv"

# CSV and Excel exports of the Reporting & export module.
module Exporters
  module_function

  def number(value)
    value.nil? ? nil : value.to_f.round(4)
  end

  # Plan data: actuals and the plan (engine forecast, override, plan value) per product and month.
  def plan_csv(plan)
    CSV.generate do |csv|
      csv << %w[product_code product_name group_code period type actual engine_forecast user_value plan_value trend_break method accuracy_pct]
      plan.products.each do |product|
        result = plan.result_for(product)
        plan.actuals_for(product).each do |period, value|
          csv << [product.code, product.name, product.product_group&.code, period.strftime("%Y-%m"), "actual",
                  number(value), nil, nil, nil, nil, nil, nil]
        end
        plan.calculator(product)&.rows&.each do |row|
          csv << [product.code, product.name, product.product_group&.code, row.period.strftime("%Y-%m"), "forecast",
                  nil, number(row.engine_value), number(row.user_value), number(row.plan_value),
                  row.is_break ? 1 : 0, result&.method, number(result&.accuracy)]
        end
      end
    end
  end

  # Raw data in the upload format, so it can be edited and uploaded again.
  def raw_csv(scenario)
    CSV.generate do |csv|
      csv << %w[product_code product_name period value group_code]
      scenario.products.includes(:observations, :product_group).each do |product|
        product.observations.each do |o|
          csv << [product.code, product.name, o.period.strftime("%Y-%m"), number(o.value), product.product_group&.code]
        end
      end
    end
  end

  def report_csv(report)
    CSV.generate do |csv|
      csv << ["Expected turnover", report.interval_label, "compared with", report.previous_label]
      csv << []
      csv << %w[level code name interval_total previous_year_total change_pct actual_months forecast_months accuracy_pct]
      report.product_lines.each { |l| csv << report_row("product", l) }
      report.group_lines.each { |l| csv << report_row("group", l) }
      csv << report_row("group", report.ungrouped_line) if report.ungrouped_line
      csv << report_row("total", report.total_line)
      csv << []
      { "Top rising" => report.top_rising, "Top falling" => report.top_falling,
        "Top by volume" => report.top_volume, "Worst accuracy" => report.worst_accuracy }.each do |title, lines|
        csv << [title]
        lines.each_with_index { |l, i| csv << [i + 1, l.code, l.name, number(l.current), number(l.change_pct), number(l.accuracy)] }
        csv << []
      end
    end
  end

  def report_row(level, line)
    [level, line.code, line.name, number(line.current), number(line.previous), number(line.change_pct),
     line.actual_months, line.plan_months, number(line.accuracy)]
  end

  # Forecast table for Excel: products x months, group subtotals, methods sheet.
  def forecast_xlsx(plan)
    package = Axlsx::Package.new
    book = package.workbook
    styles = book.styles
    header = styles.add_style(b: true, bg_color: "DDDDDD", border: { style: :thin, color: "999999" })
    bold = styles.add_style(b: true, num_fmt: 3)
    num = styles.add_style(num_fmt: 3)
    pct = styles.add_style(num_fmt: 2)
    periods = plan.forecast_periods

    book.add_worksheet(name: "Forecast") do |sheet|
      sheet.add_row ["Plan: #{plan.scenario.name}", "Exported #{Time.current.strftime('%Y-%m-%d %H:%M')}"]
      sheet.add_row(["Code", "Product", "Group"] + periods.map { |p| p.strftime("%Y-%m") } + ["Total"], style: header)
      plan.products.each do |product|
        values = periods.map { |p| plan.plan_for(product)[p]&.round(2) }
        sheet.add_row([product.code, product.name, product.product_group&.code] + values + [values.compact.sum.round(2)],
                      style: [nil, nil, nil] + Array.new(periods.size + 1, num))
      end
      plan.scenario.product_groups.each do |group|
        sums = plan.aggregate(plan.products_in(group))[:plan]
        values = periods.map { |p| sums[p]&.round(2) }
        sheet.add_row([group.code, "Group: #{group.name}", group.parent&.code] + values + [values.compact.sum.round(2)],
                      style: [header, header, header] + Array.new(periods.size + 1, bold))
      end
      totals = plan.aggregate(plan.products)[:plan]
      values = periods.map { |p| totals[p]&.round(2) }
      sheet.add_row(["TOTAL", "All products", nil] + values + [values.compact.sum.round(2)],
                    style: [header, header, header] + Array.new(periods.size + 1, bold))
      sheet.column_widths 14, 30, 10
    end

    book.add_worksheet(name: "Methods") do |sheet|
      sheet.add_row ["Code", "Product", "Observations", "Length category", "Seasonal", "Method", "Parameters",
                     "Accuracy %", "Metric", "Indicator", "Candidates (hold-out score %)"], style: header
      plan.products.each do |product|
        r = plan.result_for(product)
        next sheet.add_row([product.code, product.name, "not forecast yet"]) unless r

        candidates = r.candidates.map { |c| "#{c[:method]}=#{c[:score] ? c[:score].round(2) : 'n/a'}" }.join("; ")
        sheet.add_row [product.code, product.name, r.observations_count, r.length_category, r.seasonal ? "yes" : "no",
                       r.manual_required? ? "manual planning" : r.method_label, r.params.to_json,
                       r.accuracy&.to_f&.round(2), r.accuracy_metric, r.traffic_light, candidates],
                      style: [nil, nil, nil, nil, nil, nil, nil, pct]
      end
    end

    book.add_worksheet(name: "Actuals") do |sheet|
      sheet.add_row %w[product_code product_name period value interpolated], style: header
      plan.scenario.products.includes(:observations).each do |product|
        product.observations.each do |o|
          sheet.add_row [product.code, product.name, o.period.strftime("%Y-%m"), o.value.to_f, o.interpolated ? "yes" : ""]
        end
      end
    end

    package.to_stream.read
  end

  def report_xlsx(report)
    package = Axlsx::Package.new
    book = package.workbook
    header = book.styles.add_style(b: true, bg_color: "DDDDDD")
    num = book.styles.add_style(num_fmt: 3)

    book.add_worksheet(name: "KPI") do |sheet|
      sheet.add_row ["Expected turnover #{report.interval_label} vs #{report.previous_label}"]
      sheet.add_row ["Level", "Code", "Name", "Interval total", "Previous year", "Change %", "Actual months", "Forecast months"], style: header
      lines = report.product_lines.map { |l| ["Product", l] } + report.group_lines.map { |l| ["Group", l] }
      lines << ["Group", report.ungrouped_line] if report.ungrouped_line
      lines << ["Total", report.total_line]
      lines.each do |level, l|
        sheet.add_row [level, l.code, l.name, number(l.current), number(l.previous), l.change_pct&.round(1), l.actual_months, l.plan_months],
                      style: [nil, nil, nil, num, num]
      end
    end

    { "Top rising" => report.top_rising, "Top falling" => report.top_falling,
      "Top volume" => report.top_volume, "Worst accuracy" => report.worst_accuracy }.each do |title, lines|
      book.add_worksheet(name: title) do |sheet|
        sheet.add_row ["#", "Code", "Name", "Interval total", "Change %", "Accuracy %"], style: header
        lines.each_with_index do |l, i|
          sheet.add_row [i + 1, l.code, l.name, number(l.current), l.change_pct&.round(1), l.accuracy&.round(2)], style: [nil, nil, nil, num]
        end
      end
    end

    package.to_stream.read
  end

  # Plan comparison: plan A vs plan B over the interval by product, group and
  # in total (difference B − A), followed by the monthly totals.
  def comparison_csv(comparison)
    CSV.generate do |csv|
      csv << ["Plan comparison", comparison.interval_label, "plan A", comparison.scenario_a.name,
              "plan B", comparison.scenario_b.name]
      csv << []
      csv << %w[level code name plan_a plan_b difference difference_pct in_plan_a in_plan_b]
      comparison_lines(comparison).each { |level, line| csv << comparison_row(level, line) }
      csv << []
      csv << ["Monthly totals"]
      csv << %w[period plan_a plan_b difference]
      comparison_months(comparison).each { |row| csv << row }
    end
  end

  def comparison_xlsx(comparison)
    package = Axlsx::Package.new
    book = package.workbook
    header = book.styles.add_style(b: true, bg_color: "DDDDDD")
    num = book.styles.add_style(num_fmt: 3)

    book.add_worksheet(name: "Comparison") do |sheet|
      sheet.add_row ["Plan comparison #{comparison.interval_label}: A = #{comparison.scenario_a.name}, " \
                     "B = #{comparison.scenario_b.name}"]
      sheet.add_row ["Level", "Code", "Name", "Plan A", "Plan B", "Difference (B - A)", "Difference %",
                     "In plan A", "In plan B"], style: header
      comparison_lines(comparison).each do |level, l|
        sheet.add_row [level.capitalize, l.code, l.name, number(l.value_a), number(l.value_b), number(l.difference),
                       l.difference_pct&.round(1), l.in_a? ? "yes" : "no", l.in_b? ? "yes" : "no"],
                      style: [nil, nil, nil, num, num, num]
      end
    end

    book.add_worksheet(name: "Monthly totals") do |sheet|
      sheet.add_row ["Month", "Plan A", "Plan B", "Difference (B - A)"], style: header
      comparison_months(comparison).each { |row| sheet.add_row row, style: [nil, num, num, num] }
    end

    package.to_stream.read
  end

  def comparison_lines(comparison)
    comparison.product_lines.map { |l| ["product", l] } + comparison.group_lines.map { |l| ["group", l] } +
      [["total", comparison.total_line]]
  end

  def comparison_row(level, line)
    [level, line.code, line.name, number(line.value_a), number(line.value_b), number(line.difference),
     number(line.difference_pct), line.in_a? ? 1 : 0, line.in_b? ? 1 : 0]
  end

  # [month, plan A total, plan B total, B − A] per month of the interval
  def comparison_months(comparison)
    totals = comparison.monthly_totals
    totals[:periods].each_with_index.map do |period, i|
      a = totals[:a][i]
      b = totals[:b][i]
      [period.strftime("%Y-%m"), number(a), number(b), a.nil? && b.nil? ? nil : number(b.to_f - a.to_f)]
    end
  end
end
