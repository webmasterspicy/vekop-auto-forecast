# Product group in a plan's hierarchy. One level of nesting is supported:
# a group may have a parent group, but a group with a parent cannot itself
# have children. Group forecasts are the sum of their members' forecasts.
class ProductGroup < ApplicationRecord
  include SeasonalSettings

  belongs_to :scenario
  belongs_to :parent, class_name: "ProductGroup", optional: true
  has_many :children, -> { order(:code) }, class_name: "ProductGroup", foreign_key: :parent_id,
                                            inverse_of: :parent, dependent: :nullify
  has_many :products, -> { order(:code) }, dependent: :nullify, inverse_of: :product_group

  normalizes :code, with: ->(code) { code.to_s.strip }

  validates :code, presence: true, length: { maximum: 40 }, uniqueness: { scope: :scenario_id }
  validates :name, presence: true, length: { maximum: 120 }
  validate :parent_is_valid

  def to_s = "#{code} – #{name}"

  # Products of this group and of its sub-groups.
  def all_products
    Product.where(product_group_id: [id, *children.ids]).order(:code)
  end

  def effective_seasonality
    return seasonality_setting unless seasonality_setting == "auto"

    parent&.effective_seasonality || "auto"
  end

  def effective_user_indices
    own_user_indices || parent&.effective_user_indices
  end

  def effective_method
    return method_setting unless method_setting == "auto"

    parent&.effective_method || "auto"
  end

  def effective_history_start
    history_start || parent&.effective_history_start
  end

  private

  def parent_is_valid
    return if parent.nil?

    errors.add(:parent, "must belong to the same plan") if parent.scenario_id != scenario_id
    errors.add(:parent, "cannot be the group itself") if parent_id == id && id.present?
    errors.add(:parent, "must be a top-level group (one level of nesting)") if parent.parent_id.present?
    errors.add(:parent, "cannot be set on a group that has sub-groups") if persisted? && children.exists?
  end
end
