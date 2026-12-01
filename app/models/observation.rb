class Observation < ApplicationRecord
  belongs_to :product, inverse_of: :observations

  validates :period, presence: true, uniqueness: { scope: :product_id }
  validates :value, presence: true, numericality: true

  # always snap the period to the first of the month
  before_validation { self.period = period&.beginning_of_month }
end
