# frozen_string_literal: true

# Generates data/samples/benchmark_series.csv: 20 synthetic monthly series
# covering every length category, with and without trend and seasonality
# (brief 6.7). Deterministic: every series has its own seeded generator, so
# the file is identical on every run and editing one series does not change
# the others.
#
#   ruby script/reference/generate_benchmark_series.rb
#
# Model: y_t = (level + slope * t) * S(month) * (1 + noise * z_t), rounded to
# whole units, where z_t is standard normal (Box-Muller on Random#rand) and
# S(month) = 1 + amplitude * sin(2*pi*(month - 3)/12) (January = 0, peak in
# July, mean 1). Intermittent series are zero with the given probability.
# All series end in 2026-11.

OUTPUT = File.expand_path("../../data/samples/benchmark_series.csv", __dir__)
SEED = 20_161_101
END_YEAR = 2026
END_MONTH = 11

# code, name, group (length category), n, level, slope per month, seasonal amplitude, noise, share of zeros
SERIES = [
  ["SYN-01", "Flat demand", "TOO_SHORT", 2, 120, 0, 0.0, 0.05, 0.0],
  ["SYN-02", "Flat demand", "SHORT", 3, 200, 0, 0.0, 0.05, 0.0],
  ["SYN-03", "Rising trend", "SHORT", 5, 150, 6, 0.0, 0.03, 0.0],
  ["SYN-04", "Flat demand", "SHORT", 8, 80, 0, 0.0, 0.08, 0.0],
  ["SYN-05", "Rising trend", "SHORT", 10, 300, 12, 0.0, 0.04, 0.0],
  ["SYN-06", "Falling trend", "SHORT", 11, 500, -15, 0.0, 0.04, 0.0],
  ["SYN-07", "Flat demand", "MEDIUM", 12, 250, 0, 0.0, 0.06, 0.0],
  ["SYN-08", "Rising trend", "MEDIUM", 15, 100, 4, 0.0, 0.05, 0.0],
  ["SYN-09", "Seasonal without trend", "MEDIUM", 18, 400, 0, 0.25, 0.04, 0.0],
  ["SYN-10", "Rising trend and seasonal", "MEDIUM", 21, 200, 3, 0.2, 0.04, 0.0],
  ["SYN-11", "Rising trend and seasonal", "MEDIUM", 24, 300, 4, 0.25, 0.03, 0.0],
  ["SYN-12", "Rising trend", "MEDIUM", 24, 150, 2.5, 0.0, 0.05, 0.0],
  ["SYN-13", "Intermittent demand with zeros", "MEDIUM", 20, 12, 0, 0.0, 0.3, 0.3],
  ["SYN-14", "Flat demand", "LONG", 30, 600, 0, 0.0, 0.05, 0.0],
  ["SYN-15", "Rising trend", "LONG", 36, 200, 3, 0.0, 0.05, 0.0],
  ["SYN-16", "Seasonal without trend", "LONG", 48, 1000, 0, 0.3, 0.04, 0.0],
  ["SYN-17", "Rising trend and seasonal", "LONG", 60, 500, 5, 0.2, 0.04, 0.0],
  ["SYN-18", "Falling trend", "LONG", 72, 900, -6, 0.0, 0.04, 0.0],
  ["SYN-19", "Rising trend and seasonal with high noise", "LONG", 96, 300, 2, 0.2, 0.12, 0.0],
  ["SYN-20", "Seasonal with falling trend", "LONG", 120, 2000, -5, 0.15, 0.05, 0.0]
].freeze

def standard_normal(random)
  u1 = 1.0 - random.rand # (0, 1]
  u2 = random.rand
  Math.sqrt(-2.0 * Math.log(u1)) * Math.cos(2.0 * Math::PI * u2)
end

def periods(n)
  last = (END_YEAR * 12) + END_MONTH - 1
  ((last - n + 1)..last).map { |m| format("%04d-%02d", m / 12, (m % 12) + 1) }
end

lines = ["product_code,product_name,period,value,group_code"]
SERIES.each_with_index do |(code, name, group, n, level, slope, amplitude, noise, zero_share), i|
  random = Random.new(SEED + i)
  periods(n).each_with_index do |period, t|
    month = period[5, 2].to_i - 1
    seasonal = 1.0 + (amplitude * Math.sin(2.0 * Math::PI * (month - 3) / 12.0))
    value = (level + (slope * t)) * seasonal * (1.0 + (noise * standard_normal(random)))
    value = 0.0 if zero_share.positive? && random.rand < zero_share
    lines << [code, "#{name} (n=#{n})", period, [value.round, 0].max, group].join(",")
  end
end

File.write(OUTPUT, lines.join("\n") + "\n", mode: "w", encoding: "UTF-8")
puts "wrote #{OUTPUT} (#{SERIES.size} series, #{lines.size - 1} rows)"
