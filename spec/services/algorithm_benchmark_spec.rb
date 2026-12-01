require "rails_helper"

RSpec.describe AlgorithmBenchmark do
  let(:report) { described_class.report }

  def row(code) = report.rows.find { |r| r.code == code }

  it "runs AirPassengers and the synthetic series through the forecast engine" do
    expect(report.rows.size).to eq(21)
    expect(report.rows.map(&:code)).to start_with("AIRPASS", "SYN-01", "SYN-02")
    expect(report.engine_seconds).to be > 0
  end

  it "reports the length category, seasonality, every candidate's score and the selected method" do
    airpass = row("AIRPASS")

    expect(airpass).to have_attributes(n: 144, length_category: :long, seasonal: true, seasonality_source: :auto_detected,
                                       holdout: 12, method: "holt_winters", accuracy_metric: "MAPE", traffic_light: :green)
    expect(airpass.accuracy).to be_within(0.05).of(3.5)
    expect(airpass.method_label).to eq("Holt-Winters multiplicative")
    expect(airpass.candidates.map { |c| c["method"] }).to eq(%w[ses holt decomposition holt_winters])
    expect(airpass.candidate("holt_winters")).to include("selected" => true, "eligible" => true)
    expect(airpass.candidate("ma_trend")).to be_nil
  end

  it "matches the engine run directly on the same series" do
    rows = CSV.read(Rails.root.join("data/samples/benchmark_series.csv"), headers: true)
              .select { |r| r["product_code"] == "SYN-17" }.sort_by { |r| r["period"] }
    direct = ForecastEngine.forecast(rows.map { |r| Float(r["value"]) }, start_month: rows.first["period"][5, 2].to_i,
                                                                          horizon: 12)

    expect(row("SYN-17")).to have_attributes(n: direct.n, method: direct.method, accuracy: direct.accuracy)
  end

  it "marks too-short series as manual planning and uses sMAPE for series with zeros" do
    expect(row("SYN-01")).to have_attributes(n: 2, manual_required?: true, method_label: nil, candidates: [])
    expect(row("SYN-13").accuracy_metric).to eq("sMAPE")
  end

  it "summarises the accuracy lights and the selected methods by length category" do
    expect(report.light_counts.values.sum).to eq(report.forecast_rows.size)
    expect(report.forecast_rows.size).to eq(20)
    wins = report.wins_by_category
    expect(wins.keys).to eq(AlgorithmBenchmark::METHOD_COLUMNS.keys)
    expect(wins.values.sum { |by_category| by_category.values.sum }).to eq(20)
    expect(wins["holt_winters"][:long]).to be >= 1
  end

  it "is cached, keyed by the data files and the engine source" do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    allow(ForecastEngine).to receive(:forecast).and_call_original

    first = described_class.report
    second = described_class.report

    expect(ForecastEngine).to have_received(:forecast).exactly(21).times
    expect(second.rows.map(&:to_h)).to eq(first.rows.map(&:to_h))
    expect(described_class.new.cache_key).to include(described_class.engine_digest)
  end
end
