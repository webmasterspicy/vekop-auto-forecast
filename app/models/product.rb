class Product < ApplicationRecord
  include SeasonalSettings

  belongs_to :scenario
  belongs_to :product_group, optional: true
  belongs_to :unit, optional: true
  has_many :observations, -> { order(:period) }, dependent: :delete_all, inverse_of: :product
  has_many :forecast_results, dependent: :delete_all

  normalizes :code, with: ->(code) { code.to_s.strip }

  validates :code, presence: true, length: { maximum: 40 }, uniqueness: { scope: :scenario_id }
  validates :name, presence: true, length: { maximum: 200 }
  validate :group_in_same_scenario

  def to_s = "#{code} – #{name}"

  def series_values = observations.map { |o| o.value.to_f }
  def observations_count = observations.size
  def length_category = SeriesLength.category(observations_count)
  def first_period = observations.first&.period
  def last_period = observations.last&.period

  # own setting wins, "auto" falls back to the group (and its parent)
  def effective_seasonality
    return seasonality_setting unless seasonality_setting == "auto"

    product_group&.effective_seasonality || "auto"
  end

  def effective_user_indices
    own_user_indices || product_group&.effective_user_indices
  end

  def effective_method
    return method_setting unless method_setting == "auto"

    product_group&.effective_method || "auto"
  end

  def effective_history_start
    history_start || product_group&.effective_history_start
  end

  def forecast_observations
    start = effective_history_start
    if start
      observations.select { |o| o.period >= start }
    else
      observations.to_a
    end
  end

  def computed_indices
    rows = seasonal_indices.select { |row| row.source == "computed" }.sort_by(&:month)
    return nil unless rows.size == 12

    rows.map { |row| row.index_value.to_f }
  end

  def replace_computed_indices!(values)
    seasonal_indices.where(source: "computed").delete_all
    Array(values).each_with_index do |value, i|
      seasonal_indices.create!(month: i + 1, index_value: value.round(5), source: "computed")
    end
    seasonal_indices.reset
  end

  private

  def group_in_same_scenario
    return if product_group.nil? || product_group.scenario_id == scenario_id

    errors.add(:product_group, "must belong to the same plan")
  end
end
