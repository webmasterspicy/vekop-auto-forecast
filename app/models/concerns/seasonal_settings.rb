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
    if setting.to_s == "auto" || setting.blank?
      AUTO_METHOD_LABEL
    else
      ForecastEngine.method_label(setting)
    end
  end

  def seasonality_label = LABELS.fetch(seasonality_setting)
  def method_setting_label = SeasonalSettings.method_label(method_setting)

  # the user's 12 indices (January first), or nil if they didn't enter them
  def own_user_indices
    rows = seasonal_indices.select { |row| row.source == "user" }.sort_by(&:month)
    return nil unless rows.size == 12

    rows.map { |row| row.index_value.to_f }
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
