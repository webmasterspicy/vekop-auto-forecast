require "csv"
require "digest"

# Algorithm test report for the public project page: runs the benchmark
# series (AirPassengers and the synthetic set in data/samples) through the
# forecast engine with the settings of script/benchmark_engine.rb (horizon 12,
# automatic seasonality) and lists, per series, the length category, the
# seasonality decision, every candidate's hold-out score and the selected
# method with its accuracy.
#
# The result is kept in Rails.cache. The key includes a digest of the data
# files and of the engine source, so a new data set or engine version is
# picked up without clearing the cache.
class AlgorithmBenchmark
  FILES = %w[data/samples/air_passengers.csv data/samples/benchmark_series.csv].freeze
  HORIZON = 12
  EXPIRES_IN = 1.day
  # Short column headings for the candidate methods, in the engine's order.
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

    # The candidate Hash of a method ("eligible", "score", "selected", "note"), nil when not a candidate.
    def candidate(key) = candidates.find { |c| c["method"] == key }
  end

  Report = Struct.new(:rows, :engine_seconds, keyword_init: true) do
    def forecast_rows = rows.reject(&:manual_required?)
    def light_counts = forecast_rows.group_by(&:traffic_light).transform_values(&:size)

    # { "holt_winters" => { short: 0, medium: 0, long: 2 }, ... }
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

  # Digest of the engine source, computed once per process (the engine is
  # loaded once and not reloaded).
  def self.engine_digest
    @engine_digest ||= Digest::SHA256.hexdigest(
      Rails.root.glob("lib/forecast_engine{.rb,/**/*.rb}").sort.map { |path| File.read(path) }.join
    )
  end

  private

  def paths = FILES.map { |file| Rails.root.join(file) }.select(&:exist?)

  def data_digest = Digest::SHA256.hexdigest(paths.map { |path| File.read(path) }.join)

  # Plain Hashes (no engine objects), so the cache entry can be serialised by any store.
  def compute
    seconds = 0.0
    rows = series.map do |s|
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      result = ForecastEngine.forecast(s[:values], start_month: s[:start_month], horizon: HORIZON)
      seconds += Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      row_attributes(s, result)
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

  # The upload format: product_code,product_name,period,value,group_code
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
