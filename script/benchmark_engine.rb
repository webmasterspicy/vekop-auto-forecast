# frozen_string_literal: true

# Algorithm test report (brief 6.7): runs every sample series through the
# forecast engine with automatic seasonality and prints a Markdown table with
# each candidate method's hold-out score and the selected method.
#
#   ruby -Ilib script/benchmark_engine.rb [horizon]
#
# Reads data/samples/air_passengers.csv and data/samples/benchmark_series.csv
# (the app's upload format: product_code,product_name,period,value,group_code).

require "forecast_engine"

ROOT = File.expand_path("..", __dir__)
FILES = %w[data/samples/air_passengers.csv data/samples/benchmark_series.csv].freeze
COLUMNS = {
  "ses" => "SES",
  "holt" => "Holt",
  "ma_trend" => "MA-trend",
  "ma_trend_seasonal" => "MA-trend × SI",
  "decomposition" => "Decomp.",
  "holt_winters" => "Holt-Winters"
}.freeze

def load_series(path)
  lines = File.readlines(File.join(ROOT, path), chomp: true, encoding: "UTF-8").reject(&:empty?)
  header = lines.shift.split(",")
  rows = lines.map { |line| header.zip(line.split(",", -1)).to_h }
  rows.group_by { |row| row["product_code"] }.map do |code, series_rows|
    series_rows.sort_by! { |row| row["period"] }
    {
      code: code,
      name: series_rows.first["product_name"],
      start_month: series_rows.first["period"][5, 2].to_i,
      values: series_rows.map { |row| Float(row["value"]) }
    }
  end
end

def seasonal_cell(result)
  verdict = result.seasonal ? "yes" : "no"
  source = { auto_detected: "auto", not_tested: "not tested", user: "user" }.fetch(result.seasonality_source)
  "#{verdict} (#{source})"
end

def score_cell(result, key)
  candidate = result.candidates.find { |c| c["method"] == key }
  return "" if candidate.nil?
  return "n/e" unless candidate["eligible"]

  text = format("%.1f", candidate["score"])
  candidate["selected"] ? "**#{text}**" : text
end

horizon = Integer(ARGV.fetch(0, "12"))
series = FILES.flat_map { |path| load_series(path) }
wins = Hash.new(0)
wins_by_category = Hash.new { |h, k| h[k] = Hash.new(0) }
timings = {}

puts "| Series | Description | n | Category | Seasonal | h | #{COLUMNS.values.join(' | ')} | Selected | Accuracy |"
puts "|---|---|---:|---|---|---:|#{'---:|' * COLUMNS.size}---|---|"
series.each do |s|
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  result = ForecastEngine.forecast(s[:values], start_month: s[:start_month], horizon: horizon)
  timings[s[:code]] = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

  if result.manual_required?
    selected = "manual planning"
    accuracy = ""
  else
    selected = result.method
    accuracy = format("%.1f%% %s (%s)", result.accuracy, result.accuracy_metric, result.traffic_light)
    wins[result.method] += 1
    wins_by_category[result.length_category][result.method] += 1
  end
  cells = [s[:code], s[:name], result.n, result.length_category, seasonal_cell(result), result.holdout || "",
           *COLUMNS.keys.map { |key| score_cell(result, key) }, selected, accuracy]
  puts "| #{cells.join(' | ')} |"
end

puts
puts "Scores are hold-out errors in percent (MAPE, or sMAPE for series containing zeros); the selected method is in bold."
puts "n/e: candidate for this length category but not back-testable (see the candidate note); blank: not a candidate."
puts
puts "| Method | Selected | Short | Medium | Long |"
puts "|---|---:|---:|---:|---:|"
COLUMNS.each do |key, label|
  puts "| #{label} | #{wins[key]} | #{wins_by_category[:short][key]} | #{wins_by_category[:medium][key]} | " \
       "#{wins_by_category[:long][key]} |"
end
puts
total = timings.values.sum
slowest = timings.max_by { |_, t| t }
puts format("%d series, horizon %d, total engine time %.3f s; slowest %s %.3f s (Ruby %s).",
            series.size, horizon, total, slowest[0], slowest[1], RUBY_VERSION)
