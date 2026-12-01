class Upload < ApplicationRecord
  STATUSES = %w[validated loaded rejected].freeze
  MODES = %w[append replace].freeze

  belongs_to :scenario
  belongs_to :user

  validates :filename, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :mode, inclusion: { in: MODES }

  def validated? = status == "validated"
  def loaded? = status == "loaded"
  def rejected? = status == "rejected"
  def loadable? = validated? && rows_ok.positive?

  def issues = error_report.map(&:with_indifferent_access)
  def errors_only = issues.select { |issue| issue[:severity] == "error" }
  def warnings_only = issues.select { |issue| issue[:severity] == "warning" }
  def series = series_summary.map(&:with_indifferent_access)
end
