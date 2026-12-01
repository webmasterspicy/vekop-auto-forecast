class SeasonalIndex < ApplicationRecord
  SOURCES = %w[user computed].freeze

  belongs_to :product, optional: true
  belongs_to :product_group, optional: true

  validates :month, inclusion: { in: 1..12 }
  validates :index_value, numericality: { greater_than: 0 }
  validates :source, inclusion: { in: SOURCES }
end
