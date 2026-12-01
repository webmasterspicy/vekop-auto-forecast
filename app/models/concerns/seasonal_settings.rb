# Forecast settings shared by products and product groups ("per-product and
# combined parameterisation", application 8.2 B):
#   * seasonality: Auto / Seasonal / Non-seasonal, plus optional user-entered
#     monthly indices that override the computed ones
#   * method: Auto (most accurate) or a fixed forecast method
#   * history start: ignore actuals before this month (e.g. after a structural change)
# A product's "Auto" / blank values fall back to its group, a group's to its parent.
module SeasonalSettings
  extend ActiveSupport::Concern

  SETTINGS = %w[auto seasonal non_seasonal].freeze
  LABELS = { "auto" => "Auto (engine decides)", "seasonal" => "Seasonal", "non_seasonal" => "Non-seasonal" }.freeze
  AUTO_METHOD_LABEL = "Auto (most accurate method)".freeze

  included do
    has_many :seasonal_indices, -> { order(:month) }, dependent: :delete_all

    validates :seasonality_setting, inclusion: { in: SETTINGS }
    validates :method_setting, inclusion: { in: ->(_) { SeasonalSettings.method_settings } }

    before_validation { self.history_start = history_start&.beginning_of_month }
  end

  def self.method_settings = ["auto"] + ForecastEngine.method_keys

  def self.method_options
    [[AUTO_METHOD_LABEL, "auto"]] + ForecastEngine.method_keys.map { |key| [ForecastEngine.method_label(key), key] }
  end

  def self.method_label(setting)
    setting.to_s == "auto" || setting.blank? ? AUTO_METHOD_LABEL : ForecastEngine.method_label(setting)
  end

  def seasonality_label = LABELS.fetch(seasonality_setting)
  def method_setting_label = SeasonalSettings.method_label(method_setting)

  # The user's 12 indices (January first), or nil if none were entered.
  def own_user_indices
    rows = seasonal_indices.select { |row| row.source == "user" }.sort_by(&:month)
    rows.size == 12 ? rows.map { |row| row.index_value.to_f } : nil
  end

  def replace_user_indices!(values)
    transaction do
      seasonal_indices.where(source: "user").delete_all
      Array(values).each_with_index do |value, i|
        seasonal_indices.create!(month: i + 1, index_value: value, source: "user")
      end
      seasonal_indices.reset
    end
  end

  def update_seasonality!(setting:, indices:)
    transaction do
      update!(seasonality_setting: setting)
      replace_user_indices!(indices)
    end
  end

  def custom_forecast_settings?
    seasonality_setting != "auto" || method_setting != "auto" || history_start.present? || own_user_indices.present?
  end
end
