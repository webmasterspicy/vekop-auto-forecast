require "csv"

# Parses an uploaded CSV file and validates it with SeriesValidator.
#
# Expected columns: product_code, product_name, period (YYYY-MM), value and
# optionally group_code. UTF-8, comma or semicolon separated (Hungarian Excel
# exports use ";" and a decimal comma).
class CsvImport
  REQUIRED_COLUMNS = %w[product_code product_name period value].freeze
  OPTIONAL_COLUMNS = %w[group_code].freeze
  SEPARATORS = { "auto" => nil, "comma" => ",", "semicolon" => ";" }.freeze
  MAX_ROWS = 100_000

  Outcome = Struct.new(:separator, :validation, :fatal_issues, keyword_init: true) do
    def issues = fatal_issues + (validation&.issues || [])
    def fatal? = fatal_issues.any? || validation&.fatal?
    def rows_total = validation&.rows_total.to_i
    def rows_ok = fatal? ? 0 : validation&.rows_ok.to_i
    def rows_failed = validation ? validation.rows_failed : 0
    def valid_rows = fatal? ? [] : validation.valid_rows
    def series = validation&.series || []
  end

  def initialize(content, scenario:, user:, separator: "auto", mode: "append")
    @content = content.to_s
    @scenario = scenario
    @user = user
    @separator = SEPARATORS.fetch(separator.to_s, nil)
    @mode = mode
  end

  def call
    text = decode(@content)
    return fatal("The file is not valid UTF-8. Save it from Excel as \"CSV UTF-8\" and upload it again.") if text.nil?
    return fatal("The file is empty.") if text.strip.empty?

    separator = @separator || detect_separator(text)
    table = CSV.parse(text, col_sep: separator, headers: true, skip_blanks: true,
                            header_converters: ->(header) { header.to_s.strip.downcase })

    headers = table.headers.compact
    missing = REQUIRED_COLUMNS - headers
    if missing.any?
      return fatal("Missing column(s): #{missing.join(', ')}. The first row must contain the headers " \
                   "#{(REQUIRED_COLUMNS + OPTIONAL_COLUMNS).join(', ')} (group_code is optional). " \
                   "Found: #{headers.join(', ').presence || 'nothing'}.", separator)
    end
    return fatal("The file has more than #{MAX_ROWS} rows. Split it into smaller files.", separator) if table.size > MAX_ROWS

    rows = table.each_with_index.map do |row, index|
      {
        row: index + 2, # header is line 1
        product_code: row["product_code"], product_name: row["product_name"],
        period: row["period"], value: row["value"], group_code: row["group_code"]
      }
    end

    validation = SeriesValidator.new(rows, scenario: @scenario, user: @user, mode: @mode,
                                           decimal_comma: separator == ";").call
    unknown = headers - REQUIRED_COLUMNS - OPTIONAL_COLUMNS
    if unknown.any?
      validation.issues.unshift(SeriesValidator::Issue.new(severity: "warning", column: unknown.join(", "),
                                                          message: "unknown column(s) are ignored"))
    end
    Outcome.new(separator: separator, validation: validation, fatal_issues: [])
  rescue CSV::MalformedCSVError => e
    fatal("The file could not be read as CSV: #{e.message}", separator)
  end

  private

  def decode(content)
    text = content.dup.force_encoding(Encoding::UTF_8)
    text = text.delete_prefix("﻿")
    text.valid_encoding? ? text : nil
  end

  def detect_separator(text)
    header = text.lines.first.to_s
    header.count(";") > header.count(",") ? ";" : ","
  end

  def fatal(message, separator = nil)
    Outcome.new(separator: separator, validation: nil,
                fatal_issues: [SeriesValidator::Issue.new(severity: "error", message: message)])
  end
end
