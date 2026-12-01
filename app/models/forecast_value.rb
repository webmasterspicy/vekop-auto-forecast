# One forecast period of a product. engine_value is what the engine
# calculated; user_value is the user's override; is_break marks the start of
# a trend break. The resulting plan value is calculated by PlanCalculator.
class ForecastValue < ApplicationRecord
  belongs_to :forecast_result, inverse_of: :forecast_values

  validates :period, presence: true
end
