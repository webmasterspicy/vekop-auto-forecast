class ForecastValue < ApplicationRecord
  belongs_to :forecast_result, inverse_of: :forecast_values

  validates :period, presence: true
end
