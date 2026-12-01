module ChartsHelper
  COLORS = { actual: "#337ab7", engine: "#999999", plan: "#d9534f", previous: "#5cb85c" }.freeze

  # Chart data (labels + datasets) for an aggregated series from ScenarioPlan#aggregate.
  # The forecast lines start at the last actual so the chart reads as one line.
  def series_chart_data(series)
    periods = series[:periods]
    actual = series[:actual]
    last_actual = actual.keys.max
    bridge = ->(values) { last_actual && values.any? ? values.merge(last_actual => actual[last_actual]) : values }
    engine = bridge.call(series[:engine].reject { |period, _| actual.key?(period) })
    plan = bridge.call(series[:plan].reject { |period, _| actual.key?(period) })

    {
      labels: periods.map { |p| p.strftime("%Y-%m") },
      datasets: [
        { label: "Actual", data: periods.map { |p| actual[p]&.round(2) }, color: COLORS[:actual] },
        { label: "Forecast (engine)", data: periods.map { |p| engine[p]&.round(2) }, color: COLORS[:engine], dashed: true },
        { label: "Plan", data: periods.map { |p| plan[p]&.round(2) }, color: COLORS[:plan] }
      ]
    }
  end

  def line_chart_panel(data, id:, title:, filename:, small: false, subtitle: nil)
    render "shared/line_chart", data: data, id: id, title: title, filename: filename, small: small, subtitle: subtitle
  end
end
