# Seasonal settings shared by products and product groups: an Auto / Seasonal /
# Non-seasonal switch plus optional user-entered monthly indices that override
# the computed ones.
module SeasonalSettings
  extend ActiveSupport::Concern

  SETTINGS = %w[auto seasonal non_seasonal].freeze
  LABELS = { "auto" => "Auto (engine decides)", "seasonal" => "Seasonal", "non_seasonal" => "Non-seasonal" }.freeze

  included do
    has_many :seasonal_indices, -> { order(:month) }, dependent: :delete_all

    validates :seasonality_setting, inclusion: { in: SETTINGS }
  end

  def seasonality_label = LABELS.fetch(seasonality_setting)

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
end
