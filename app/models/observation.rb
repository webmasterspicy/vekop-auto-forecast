# One monthly actual of a product. `period` is always the first day of the month.
class Observation < ApplicationRecord
  belongs_to :product, inverse_of: :observations

  validates :period, presence: true, uniqueness: { scope: :product_id }
  validates :value, presence: true, numericality: true

  before_validation { self.period = period&.beginning_of_month }
end
