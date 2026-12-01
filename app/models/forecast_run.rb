# One execution of the forecast engine over a plan's products. Runs are
# executed by ForecastRunJob on Sidekiq so large uploads never block the UI.
class ForecastRun < ApplicationRecord
  STATUSES = %w[queued running finished failed].freeze
  IN_PROGRESS = %w[queued running].freeze
  SOURCES = %w[web api seed].freeze

  belongs_to :scenario
  belongs_to :user, optional: true
  has_many :forecast_results, dependent: :delete_all

  validates :status, inclusion: { in: STATUSES }
  validates :source, inclusion: { in: SOURCES }
  validates :horizon, numericality: { only_integer: true, in: 1..24 }

  scope :finished, -> { where(status: "finished") }

  def queued? = status == "queued"
  def running? = status == "running"
  def finished? = status == "finished"
  def failed? = status == "failed"
  def in_progress? = IN_PROGRESS.include?(status)

  def progress_percent
    return 100 if finished?
    return 0 if products_total.zero?

    ((products_done.to_f / products_total) * 100).floor
  end

  def duration
    return nil unless started_at && finished_at

    finished_at - started_at
  end

  def as_status_json
    {
      id: id,
      status: status,
      horizon: horizon,
      products_total: products_total,
      products_done: products_done,
      progress: progress_percent,
      error: error_message,
      started_at: started_at&.iso8601,
      finished_at: finished_at&.iso8601
    }
  end
end
