# Format and suitability validation of time-series rows, shared by the CSV
# upload and the API (POST /api/v1/series).
#
# Input rows are hashes with product_code, product_name, period (YYYY-MM),
# value and optional group_code, plus the source row number for the report.
# Errors exclude a row; warnings are informational. Fatal problems (e.g. the
# demo tier's one-series limit) reject the whole upload.
class SeriesValidator
  PERIOD_FORMAT = /\A(\d{4})-(\d{1,2})\z/

  Issue = Struct.new(:row, :column, :severity, :message, keyword_init: true) do
    def to_h = super.compact.transform_keys(&:to_s)
  end

  Result = Struct.new(:valid_rows, :issues, :series, :rows_total, keyword_init: true) do
    def fatal? = issues.any? { |issue| issue.severity == "error" && issue.row.nil? }
    def errors = issues.select { |issue| issue.severity == "error" }
    def warnings = issues.select { |issue| issue.severity == "warning" }
    def rows_failed = errors.filter_map(&:row).uniq.size
    def rows_ok = valid_rows.size
  end

  def self.parse_number(raw, decimal_comma: false)
    return raw.to_f if raw.is_a?(Numeric)

    text = raw.to_s.strip.delete("   '")
    return nil if text.empty?

    if text.include?(",") && text.include?(".")
      # the separator that comes last is the decimal separator
      text = text.rindex(",") > text.rindex(".") ? text.delete(".").tr(",", ".") : text.delete(",")
    elsif text.include?(",")
      text = decimal_comma || text.count(",") == 1 && text !~ /,\d{3}\z/ ? text.tr(",", ".") : text.delete(",")
    end
    text.match?(/\A[-+]?\d+(\.\d+)?\z/) ? text.to_f : nil
  end

  def self.parse_period(raw)
    match = PERIOD_FORMAT.match(raw.to_s.strip)
    return nil unless match

    month = match[2].to_i
    return nil unless (1..12).cover?(month)

    Date.new(match[1].to_i, month, 1)
  end

  def initialize(rows, scenario:, user:, mode: "append", decimal_comma: false)
    @rows = rows
    @scenario = scenario
    @user = user
    @mode = mode
    @decimal_comma = decimal_comma
  end

  def call
    issues = []
    valid = []
    seen = {}
    names = {}
    groups = {}

    @rows.each do |row|
      line = row[:row]
      row_issues = []
      code = row[:product_code].to_s.strip
      name = row[:product_name].to_s.strip
      group_code = row[:group_code].to_s.strip.presence
      period = self.class.parse_period(row[:period])
      value = self.class.parse_number(row[:value], decimal_comma: @decimal_comma)

      row_issues << issue(line, "product_code", "is empty") if code.empty?
      row_issues << issue(line, "product_code", "is longer than 40 characters") if code.length > 40
      row_issues << issue(line, "product_name", "is empty") if name.empty?
      if row[:period].to_s.strip.empty?
        row_issues << issue(line, "period", "is empty")
      elsif period.nil?
        row_issues << issue(line, "period", "\"#{row[:period]}\" is not a valid month; use YYYY-MM (e.g. 2016-11)")
      end
      if row[:value].to_s.strip.empty?
        row_issues << issue(line, "value", "is empty")
      elsif value.nil?
        row_issues << issue(line, "value", "\"#{row[:value]}\" is not a number")
      end

      if row_issues.empty?
        key = [code, period]
        if seen.key?(key)
          row_issues << issue(line, "period", "duplicate: #{code} #{period.strftime('%Y-%m')} already appears in row #{seen[key]}")
        else
          seen[key] = line
        end
      end

      if row_issues.empty?
        if names.key?(code) && names[code] != name
          issues << issue(line, "product_name", "differs from the first name given for #{code} (\"#{names[code]}\"); the first one is used", "warning")
        end
        names[code] ||= name
        groups[code] ||= group_code
        valid << { product_code: code, product_name: names[code], period: period, value: value, group_code: groups[code] }
      end
      issues.concat(row_issues)
    end

    series = summarize(valid, issues)
    check_tier_limit(series, issues)

    Result.new(valid_rows: valid, issues: issues, series: series, rows_total: @rows.size)
  end

  private

  def issue(row, column, message, severity = "error")
    Issue.new(row: row, column: column, severity: severity, message: message)
  end

  # Per-series suitability: length category, gaps and negative values.
  def summarize(valid, issues)
    existing = @mode == "append" ? existing_periods : {}

    valid.group_by { |r| r[:product_code] }.map do |code, rows|
      periods = (rows.map { |r| r[:period] } + existing.fetch(code, [])).uniq.sort
      span = months_between(periods.first, periods.last) + 1
      gaps = span - periods.size
      negatives = rows.count { |r| r[:value].negative? }
      category = SeriesLength.category(span)

      issues << issue(nil, code, "#{gaps} missing month(s) between #{periods.first.strftime('%Y-%m')} and #{periods.last.strftime('%Y-%m')}; they will be filled by linear interpolation", "warning") if gaps.positive?
      issues << issue(nil, code, "#{negatives} negative value(s) (returns or corrections?) are kept as they are", "warning") if negatives.positive?
      issues << issue(nil, code, "only #{span} month(s) of data: no automatic forecast, the plan has to be entered manually", "warning") if category == :too_short

      {
        "code" => code,
        "name" => rows.first[:product_name],
        "group_code" => rows.first[:group_code],
        "rows" => rows.size,
        "existing" => existing.fetch(code, []).size,
        "first" => periods.first.strftime("%Y-%m"),
        "last" => periods.last.strftime("%Y-%m"),
        "length" => span,
        "gaps" => gaps,
        "negatives" => negatives,
        "category" => category.to_s
      }
    end
  end

  def check_tier_limit(series, issues)
    return if @user.full?

    limit = AppSetting.get(:demo_max_products)
    codes = series.map { |s| s["code"] }
    codes |= @scenario.products.pluck(:code) if @mode == "append"
    return if codes.size <= limit

    issues << issue(nil, nil, "The demo version allows #{limit} product series per plan, but this upload would give the plan #{codes.size} (#{codes.first(5).join(', ')}#{', ...' if codes.size > 5}). Upload one product, or request the full version.")
  end

  def existing_periods
    Observation.joins(:product).where(products: { scenario_id: @scenario.id })
               .pluck("products.code", :period)
               .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
  end

  def months_between(from, to) = (to.year * 12 + to.month) - (from.year * 12 + from.month)
end
