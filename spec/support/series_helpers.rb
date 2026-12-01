# Small deterministic monthly series and CSV files for the application specs.
module SeriesSpecHelpers
  # Multiplicative seasonal profile, January first, mean exactly 1.
  PROFILE = [0.8, 0.85, 0.95, 1.0, 1.05, 1.15, 1.25, 1.2, 1.05, 0.95, 0.85, 0.9].freeze
  HEADER = %w[product_code product_name period value group_code].freeze

  module_function

  # Trend * season, no noise: (level + slope * t) * PROFILE[month].
  def seasonal_values(count, level: 100.0, slope: 2.0, start_month: 1)
    Array.new(count) { |t| ((level + (slope * t)) * PROFILE[(start_month - 1 + t) % 12]).round(2) }
  end

  # CSV text in the upload format. Each series is a Hash with :code, :values
  # and optionally :name, :group and :start (a Date, default 2022-01).
  def series_csv(*series, separator: ",")
    lines = [HEADER.join(separator)]
    series.each do |s|
      start = s.fetch(:start, Date.new(2022, 1, 1))
      s.fetch(:values).each_with_index do |value, i|
        lines << [s[:code], s.fetch(:name, "Product #{s[:code]}"), (start >> i).strftime("%Y-%m"), value,
                  s[:group]].join(separator)
      end
    end
    "#{lines.join("\n")}\n"
  end

  # API rows (POST /api/v1/series) for one series.
  def series_rows(code:, values:, start: Date.new(2022, 1, 1), name: "Product #{code}", group: nil)
    values.each_with_index.map do |value, i|
      { product_code: code, product_name: name, period: (start >> i).strftime("%Y-%m"), value: value,
        group_code: group }.compact
    end
  end
end

# A CSV file on disk, wrapped as a multipart upload for request specs.
module UploadSpecHelpers
  def csv_upload(content, filename: "data.csv")
    file = Tempfile.new(["upload", ".csv"], binmode: true)
    file.write(content)
    file.flush
    upload_tempfiles << file
    Rack::Test::UploadedFile.new(file.path, "text/csv", true, original_filename: filename)
  end

  def upload_tempfiles
    @upload_tempfiles ||= []
  end
end

module ApiSpecHelpers
  def api_headers(user)
    { "Authorization" => "Token token=#{user.api_token}" }
  end
end

RSpec.configure do |config|
  config.include SeriesSpecHelpers
  config.include UploadSpecHelpers, type: :request
  config.include ApiSpecHelpers, type: :request
  config.after(type: :request) { upload_tempfiles.each(&:close!) }
end
