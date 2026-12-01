class ForecastResult < ApplicationRecord
  STATUSES = %w[ok manual_required].freeze

  belongs_to :forecast_run
  belongs_to :product
  has_many :forecast_values, -> { order(:period) }, dependent: :delete_all, inverse_of: :forecast_result

  validates :status, inclusion: { in: STATUSES }

  def ok? = status == "ok"
  def manual_required? = status == "manual_required"

  def traffic_light = AccuracyIndicator.light(accuracy)

  def candidates = candidate_scores.map(&:with_indifferent_access)

  def length_category_label = SeriesLength.label(length_category)

  # indices used when we recalc the trend breaks
  def adjustment_indices
    return nil unless seasonal? && seasonal_indices.is_a?(Array) && seasonal_indices.size == 12

    seasonal_indices.map(&:to_f)
  end

  def corrected?
    forecast_values.any? { |value| value.user_value.present? || value.is_break? }
  end
end
