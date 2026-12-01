# Generates the demo datasets in data/samples (deterministic, seeded):
#
#   company_sales_hu.csv   – a small FMCG company: 10 products in 3 groups with
#                            series of every length category; semicolon
#                            separated with decimal commas, as Hungarian Excel
#                            exports are
#   single_product.csv     – one product, comma separated (demo tier)
#   invalid_example.csv    – a file with typical mistakes, to show the
#                            validation report
#
# Usage: ruby script/generate_demo_data.rb
require "csv"
require "date"

LAST_MONTH = Date.new(2026, 11, 1)
OUT = File.expand_path("../data/samples", __dir__)
rng = Random.new(2016)

# code, name, group, months, level, trend per month (relative), seasonal amplitude, peak month, noise
PRODUCTS = [
  ["P-100", "Mineral water 1.5l", "BEV", 60, 18_500, 0.004, 0.30, 7, 0.04],
  ["P-110", "Orange juice 1l", "BEV", 48, 9_200, 0.002, 0.12, 12, 0.05],
  ["P-120", "Energy drink 0.25l", "BEV", 18, 4_100, 0.025, 0.0, 1, 0.05],
  ["P-200", "UHT milk 1.5% 1l", "DAIRY", 60, 22_000, 0.000, 0.04, 12, 0.03],
  ["P-210", "Fruit yoghurt 150g", "DAIRY", 36, 7_400, 0.003, 0.18, 6, 0.05],
  ["P-220", "Butter 250g", "DAIRY", 8, 5_300, 0.010, 0.0, 1, 0.04],
  ["P-300", "Potato chips 150g", "SNACK", 60, 6_800, 0.003, 0.15, 12, 0.06],
  ["P-310", "Milk chocolate 100g", "SNACK", 60, 8_900, 0.001, 0.45, 12, 0.05],
  ["P-320", "Protein bar 45g", "SNACK", 2, 1_200, 0.0, 0.0, 1, 0.05],
  ["P-900", "Christmas gift box", nil, 30, 2_500, 0.002, 0.85, 12, 0.08]
].freeze

def seasonal(month, amplitude, peak)
  1 + amplitude * Math.cos(2 * Math::PI * (month - peak) / 12.0)
end

def hu_number(value)
  format("%.1f", value).tr(".", ",")
end

Dir.mkdir(OUT) unless Dir.exist?(OUT)

File.open(File.join(OUT, "company_sales_hu.csv"), "w") do |file|
  file.puts "product_code;product_name;period;value;group_code"
  PRODUCTS.each do |code, name, group, months, level, trend, amplitude, peak, noise|
    first = LAST_MONTH << (months - 1)
    months.times do |t|
      period = first >> t
      value = level * (1 + trend)**t * seasonal(period.month, amplitude, peak) * (1 + noise * (rng.rand * 2 - 1))
      file.puts [code, name, period.strftime("%Y-%m"), hu_number(value), group].join(";")
    end
  end
end

CSV.open(File.join(OUT, "single_product.csv"), "w") do |csv|
  csv << %w[product_code product_name period value]
  first = LAST_MONTH << 35
  36.times do |t|
    period = first >> t
    value = 14_000 * 1.006**t * seasonal(period.month, 0.22, 8) * (1 + 0.04 * (rng.rand * 2 - 1))
    csv << ["W-01", "Ice cream 1l", period.strftime("%Y-%m"), value.round(1)]
  end
end

File.write(File.join(OUT, "invalid_example.csv"), <<~CSV)
  product_code,product_name,period,value,group_code
  A-1,Product A,2026-01,100,G1
  A-1,Product A,2026-02,abc,G1
  A-1,Product A,2026/03,120,G1
  A-1,Product A,2026-02,130,G1
  A-1,Product A,2026-06,-15,G1
  ,Product B,2026-01,50,G1
  B-1,Product B,2026-13,55,G1
  B-1,,2026-02,60,G1
  B-1,Product B,2026-03,,G1
CSV

puts "Wrote #{Dir[File.join(OUT, '*.csv')].map { |f| File.basename(f) }.sort.join(', ')}"
