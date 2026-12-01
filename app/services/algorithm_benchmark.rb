require "csv"
require "digest"

class AlgorithmBenchmark
  FILES = %w[data/samples/air_passengers.csv data/samples/benchmark_series.csv].freeze
  HORIZON = 12
  EXPIRES_IN = 1.day
  # short column headings, in the engine's order
  METHOD_COLUMNS = {
    "ses" => "SES",
    "holt" => "Holt",
    "ma_trend" => "MA-trend",
    "ma_trend_seasonal" => "MA-trend × SI",
    "decomposition" => "Decomp.",
    "holt_winters" => "Holt-Winters"
  }.freeze

  Row = Struct.new(:code, :name, :n, :length_category, :seasonal, :seasonality_source, :holdout,
                   :method, :accuracy, :accuracy_metric, :traffic_light, :candidates, keyword_init: true) do
    def manual_required? = method.nil?
    def method_label = method && ForecastEngine.method_label(method)

    def candidate(key) = candidates.find { |c| c["method"] == key }
  end

  Report = Struct.new(:rows, :engine_seconds, keyword_init: true) do
    def forecast_rows = rows.reject(&:manual_required?)
    def light_counts = forecast_rows.group_by(&:traffic_light).transform_values(&:size)

    def wins_by_category
      METHOD_COLUMNS.keys.index_with do |key|
        %i[short medium long].index_with { |category| forecast_rows.count { |r| r.method == key && r.length_category == category } }
      end
    end

    def seasonal_rows = forecast_rows.select(&:seasonal)
  end

  def self.report = new.report

  def report
    data = Rails.cache.fetch(cache_key, expires_in: EXPIRES_IN) { compute }
    Report.new(rows: data[:rows].map { |attributes| Row.new(**attributes) }, engine_seconds: data[:engine_seconds])
  end

  def cache_key
    ["algorithm_benchmark", HORIZON, data_digest, self.class.engine_digest]
  end

  # digest of the engine source, worked out once per process
  def self.engine_digest
    @engine_digest ||= Digest::SHA256.hexdigest(
      Rails.root.glob("lib/forecast_engine{.rb,/**/*.rb}").sort.map { |path| File.read(path) }.join
    )
  end

  private

  def paths = FILES.map { |file| Rails.root.join(file) }.select(&:exist?)

  def data_digest = Digest::SHA256.hexdigest(paths.map { |path| File.read(path) }.join)

  # plain hashes, no engine objects, so any cache store can serialise this
  def compute
    seconds = 0.0
    rows = []
    series.each do |s|
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      result = ForecastEngine.forecast(s[:values], start_month: s[:start_month], horizon: HORIZON)
      seconds += Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      rows << row_attributes(s, result)
    end
    { rows: rows, engine_seconds: seconds }
  end

  def row_attributes(series, result)
    {
      code: series[:code], name: series[:name], n: result.n, length_category: result.length_category,
      seasonal: result.seasonal, seasonality_source: result.seasonality_source, holdout: result.holdout,
      method: result.method, accuracy: result.accuracy, accuracy_metric: result.accuracy_metric,
      traffic_light: result.traffic_light,
      candidates: result.candidates.map { |c| c.slice("method", "eligible", "score", "selected", "note") }
    }
  end

  # same shape as an upload: product_code,product_name,period,value,group_code
  def series
    paths.flat_map do |path|
      rows = CSV.read(path, headers: true, encoding: "bom|utf-8")
      rows.group_by { |row| row["product_code"] }.map do |code, series_rows|
        series_rows = series_rows.sort_by { |row| row["period"] }
        { code: code, name: series_rows.first["product_name"], start_month: series_rows.first["period"][5, 2].to_i,
          values: series_rows.map { |row| Float(row["value"]) } }
      end
    end
  end
end
