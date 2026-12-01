# Unit of measure (master data), e.g. "pcs", "kg", "HUF".
class Unit < ApplicationRecord
  has_many :products, dependent: :nullify

  validates :code, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 16 }
  validates :name, presence: true, length: { maximum: 80 }

  default_scope { order(:code) }

  def to_s = code
end
