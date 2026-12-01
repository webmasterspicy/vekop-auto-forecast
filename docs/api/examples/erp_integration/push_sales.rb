#!/usr/bin/env ruby
# Example ERP integration: push a monthly sales export (CSV) to Auto-Forecast,
# start a forecast and print the results – the way a nightly ERP job would.
#
#   AF_URL=http://localhost:3000 AF_TOKEN=... ruby push_sales.rb sales_export.csv [plan_id]
#
# The CSV has the upload format (product_code, product_name, period, value,
# group_code; comma or semicolon separated). Without plan_id a new plan is
# created. Uses only the Ruby standard library.
require "csv"
require "json"
require "net/http"
require "uri"

BASE = ENV.fetch("AF_URL", "http://localhost:3000").chomp("/") + "/api/v1"
TOKEN = ENV.fetch("AF_TOKEN") { abort "Set AF_TOKEN to your API token (profile page)." }
file = ARGV[0] or abort "Usage: ruby push_sales.rb sales_export.csv [plan_id]"
plan_id = ARGV[1]

def request(method, path, body = nil)
  uri = URI("#{BASE}#{path}")
  req = (method == :post ? Net::HTTP::Post : Net::HTTP::Get).new(uri)
  req["Authorization"] = "Token token=#{TOKEN}"
  req["Content-Type"] = "application/json"
  req["Accept"] = "application/json"
  req.body = JSON.generate(body) if body
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") { |http| http.request(req) }
  data = JSON.parse(res.body) rescue { "raw" => res.body }
  abort "#{method.upcase} #{path} failed (#{res.code}): #{data}" unless res.code.start_with?("2")
  data
end

# 1. Read the ERP export
text = File.read(file, encoding: "bom|utf-8")
separator = text.lines.first.count(";") > text.lines.first.count(",") ? ";" : ","
rows = CSV.parse(text, col_sep: separator, headers: true).map do |row|
  {
    product_code: row["product_code"], product_name: row["product_name"], period: row["period"],
    value: row["value"].to_s.tr(",", "."), group_code: row["group_code"]
  }
end
puts "Read #{rows.size} rows from #{file}"

# 2. Push the data
payload = { mode: "append", data: rows }
payload[plan_id ? :plan_id : :plan_name] = plan_id || "ERP import #{Time.now.strftime('%Y-%m-%d %H:%M')}"
loaded = request(:post, "/series", payload)
plan_id = loaded["plan_id"]
puts "Plan #{plan_id}: #{loaded['rows_loaded']} rows loaded, #{loaded['rows_rejected']} rejected, " \
     "#{loaded['months_interpolated']} months interpolated"
loaded["issues"].first(10).each { |i| puts "  #{i['severity']}: row #{i['row'] || '-'} #{i['column']} #{i['message']}" }

# 3. Start the forecast and wait for it
run = request(:post, "/forecasts", { plan_id: plan_id, horizon: 12 })
print "Forecast run #{run['id']} queued"
loop do
  sleep 1
  run = request(:get, "/forecasts/#{run['id']}")
  print "."
  break if %w[finished failed].include?(run["status"])
end
puts " #{run['status']}"
abort "Forecast failed: #{run['error']}" if run["status"] == "failed"

# 4. Print the results (in a real integration: write them back into the ERP)
run["results"].each do |r|
  accuracy = r["accuracy"] ? format("%.1f%% %s (%s)", r["accuracy"], r["accuracy_metric"], r["traffic_light"]) : "manual planning"
  first = r["forecast"].first
  puts format("%-10s %-32s %-45s next month: %s", r["product_code"], r["product_name"].to_s[0, 32],
              "#{r['method_label'] || '-'} – #{accuracy}", first && first["plan"] ? first["plan"].round(1) : "-")
end
