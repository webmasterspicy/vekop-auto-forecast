# A named forecast plan. Shown as "Plan" in the UI.
# Active plans can be edited; archived plans are read-only and can be
# reopened (viewed) and copied into a new plan.
class Scenario < ApplicationRecord
  STATUSES = %w[active archived].freeze

  belongs_to :user
  belongs_to :copied_from, class_name: "Scenario", optional: true
  has_many :copies, class_name: "Scenario", foreign_key: :copied_from_id, inverse_of: :copied_from

  # Child rows are removed by ON DELETE CASCADE foreign keys.
  has_many :product_groups, -> { order(:code) }, inverse_of: :scenario
  has_many :products, -> { order(:code) }, inverse_of: :scenario
  has_many :observations, through: :products
  has_many :uploads, -> { order(created_at: :desc) }, inverse_of: :scenario
  has_many :forecast_runs, -> { order(created_at: :desc) }, inverse_of: :scenario

  validates :name, presence: true, length: { maximum: 120 }
  validates :status, inclusion: { in: STATUSES }
  validates :horizon, numericality: { only_integer: true, greater_than: 0 }
  validate :horizon_within_limit

  scope :active, -> { where(status: "active") }
  scope :archived, -> { where(status: "archived") }
  scope :recent, -> { order(updated_at: :desc) }

  def active? = status == "active"
  def archived? = status == "archived"
  def read_only? = archived?

  def archive!
    update!(status: "archived", archived_at: Time.current)
  end

  def latest_run
    forecast_runs.unscope(:order).where(status: "finished").order(finished_at: :desc, id: :desc).first
  end

  def pending_run
    forecast_runs.where(status: ForecastRun::IN_PROGRESS).first
  end

  def current_results
    run = latest_run
    return ForecastResult.none unless run

    run.forecast_results.includes(:product)
  end

  def result_for(product)
    latest_run&.forecast_results&.find_by(product_id: product.id)
  end

  def first_actual_period = observations.minimum(:period)
  def last_actual_period = observations.maximum(:period)

  def top_level_groups
    product_groups.where(parent_id: nil)
  end

  def ungrouped_products
    products.where(product_group_id: nil)
  end

  private

  def horizon_within_limit
    max = AppSetting.get(:max_horizon)
    errors.add(:horizon, "must be at most #{max} months") if horizon.to_i > max
  end
end
