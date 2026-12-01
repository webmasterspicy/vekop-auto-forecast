# Loads validated time-series rows into a plan (used by CSV uploads and the API).
#
#   append  – new products and months are added, existing months are overwritten
#   replace – the plan's existing data is replaced by the rows
#
# Missing months inside a series are filled by linear interpolation and
# flagged, so the forecast engine always gets a continuous monthly series.
class SeriesIngest
  Stats = Struct.new(:products_created, :products_updated, :observations, :interpolated, :groups_created,
                     keyword_init: true)

  def initialize(scenario, rows, mode: "append")
    @scenario = scenario
    @rows = rows.map { |row| row.to_h.symbolize_keys }
    @mode = mode
  end

  def call
    stats = Stats.new(products_created: 0, products_updated: 0, observations: 0, interpolated: 0, groups_created: 0)

    Scenario.transaction do
      by_code = @rows.group_by { |row| row[:product_code] }

      if @mode == "replace"
        @scenario.products.where.not(code: by_code.keys).destroy_all
        Observation.where(product_id: @scenario.products.select(:id)).delete_all
      end

      groups = ensure_groups(stats)
      now = Time.current

      by_code.each do |code, rows|
        product = @scenario.products.find_or_initialize_by(code: code)
        product.new_record? ? stats.products_created += 1 : stats.products_updated += 1
        product.name = rows.first[:product_name]
        group_code = rows.first[:group_code]
        product.product_group = groups[group_code] if group_code.present?
        product.save!

        records = rows.map do |row|
          { product_id: product.id, period: to_period(row[:period]), value: row[:value].to_f, interpolated: false }
        end
        Observation.upsert_all(records, unique_by: %i[product_id period], record_timestamps: false)
        stats.observations += records.size
        stats.interpolated += fill_gaps(product)
      end

      @scenario.update_columns(updated_at: now)
    end

    stats
  end

  # Re-creates the interpolated months of a product after its actuals were
  # edited by hand. Returns the number of months filled.
  def self.refill_gaps(product)
    new(product.scenario, []).send(:fill_gaps, product)
  end

  private

  def ensure_groups(stats)
    codes = @rows.filter_map { |row| row[:group_code].presence }.uniq
    codes.index_with do |code|
      @scenario.product_groups.find_or_create_by!(code: code) do |group|
        group.name = code
        stats.groups_created += 1
      end
    end
  end

  def fill_gaps(product)
    points = product.observations.reload.map { |o| [o.period, o.value.to_f, o.interpolated] }
    real = points.reject(&:last)
    Observation.where(product_id: product.id, interpolated: true).delete_all
    return 0 if real.size < 2

    filled = []
    real.each_cons(2) do |(from, from_value, _), (to, to_value, _)|
      steps = months_between(from, to)
      next if steps <= 1

      (1...steps).each do |k|
        value = from_value + (to_value - from_value) * k / steps
        filled << { product_id: product.id, period: from >> k, value: value.round(4), interpolated: true }
      end
    end
    Observation.insert_all(filled, record_timestamps: false) if filled.any?
    product.observations.reset
    filled.size
  end

  def to_period(value)
    value.is_a?(Date) ? value.beginning_of_month : SeriesValidator.parse_period(value.to_s)
  end

  def months_between(from, to) = (to.year * 12 + to.month) - (from.year * 12 + from.month)
end
