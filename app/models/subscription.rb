# An order for the full version and, once paid, the period it grants (13 C:
# "online monthly-subscription service", "monthly, quarterly and annual
# subscription options").
#
#   pending_payment --payment recorded--> active --ends_on has passed--> expired
#          |                                 |
#          +--- cancelled (user or admin) <--+ (admin only)
#
# There is no payment provider: the user pays by bank transfer against the
# pro-forma invoice e-mailed with the order, quoting the payment reference,
# and an administrator records the payment (PaymentRecorder). A payment
# gateway would place orders with its own payment_method and call the same
# PaymentRecorder from its confirmation callback.
#
# starts_on and ends_on are both covered days: a monthly subscription paid on
# 2026-12-01 runs from 2026-12-01 to 2026-12-31.
class Subscription < ApplicationRecord
  STATUSES = %w[pending_payment active expired cancelled].freeze
  STATUS_LABELS = { "pending_payment" => "Waiting for payment", "active" => "Active", "expired" => "Expired",
                    "cancelled" => "Cancelled" }.freeze
  PAYMENT_METHODS = { "bank_transfer" => "Bank transfer" }.freeze
  REFERENCE_FORMAT = /\AAF-\d{4}-\d{6}\z/

  belongs_to :user
  belongs_to :recorded_by, class_name: "User", optional: true
  belongs_to :cancelled_by, class_name: "User", optional: true

  validates :period, inclusion: { in: BillingPeriod::KEYS }
  validates :months, numericality: { only_integer: true, greater_than: 0 }
  validates :amount, numericality: { greater_than_or_equal_to: 0 }
  validates :currency, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :payment_method, inclusion: { in: PAYMENT_METHODS.keys }
  validates :reference, presence: true, uniqueness: true, format: { with: REFERENCE_FORMAT }
  validates :paid_on, :starts_on, :ends_on, presence: true, if: -> { active? || expired? }

  before_validation :assign_reference, on: :create

  scope :pending_payment, -> { where(status: "pending_payment") }
  scope :active, -> { where(status: "active") }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  # Paid subscriptions whose period includes +date+.
  scope :covering, ->(date) { active.where(starts_on: ..date, ends_on: date..) }
  scope :search, lambda { |term|
    next all if term.blank?

    like = "%#{sanitize_sql_like(term.strip)}%"
    joins(:user).where("subscriptions.reference ILIKE :q OR users.email ILIKE :q OR users.name ILIKE :q " \
                       "OR users.company ILIKE :q", q: like)
  }

  STATUSES.each { |name| define_method(:"#{name}?") { status == name } }

  # A new order at today's prices.
  def self.order_for(user, period, today: Date.current)
    billing = BillingPeriod.find(period) or raise ArgumentError, "unknown billing period #{period.inspect}"

    user.subscriptions.new(period: billing.key, months: billing.months, amount: billing.price,
                           currency: billing.currency, status: "pending_payment",
                           payment_due_on: today + AppSetting.get(:payment_due_days))
  end

  # "AF-<year>-<6 random digits>", quoted by the customer in the bank transfer.
  def self.generate_reference(year = Date.current.year)
    loop do
      reference = format("AF-%<year>d-%<number>06d", year: year, number: SecureRandom.random_number(1_000_000))
      break reference unless exists?(reference: reference)
    end
  end

  def billing_period = BillingPeriod.find(period)
  def period_label = BillingPeriod::LABELS.fetch(period, period)
  def status_label = STATUS_LABELS.fetch(status, status)
  def payment_method_label = PAYMENT_METHODS.fetch(payment_method, payment_method)
  def duration = months == 1 ? "1 month" : "#{months} months"

  def current?(date = Date.current) = active? && starts_on <= date && ends_on >= date
  def upcoming?(date = Date.current) = active? && starts_on > date
  def paid? = paid_on.present?
  def overdue?(date = Date.current) = pending_payment? && payment_due_on.present? && payment_due_on < date

  # The first day this order would cover if paid on +paid_on+: the payment
  # date, or the day after the user's latest paid period ends (renewal).
  def start_date_for(paid_on)
    latest_end = user.subscriptions.active.where.not(id: id).maximum(:ends_on)
    latest_end && latest_end >= paid_on ? latest_end + 1 : paid_on
  end

  def activate!(paid_on:, note: nil, recorded_by: nil)
    raise ArgumentError, "only an order waiting for payment can be activated" unless pending_payment?

    start = start_date_for(paid_on)
    update!(status: "active", paid_on: paid_on, payment_note: note.presence, recorded_by: recorded_by,
            starts_on: start, ends_on: start.advance(months: months) - 1)
  end

  def cancel!(by: nil)
    update!(status: "cancelled", cancelled_at: Time.current, cancelled_by: by)
  end

  def expire!
    update!(status: "expired", expired_at: Time.current)
  end

  private

  def assign_reference
    self.reference ||= self.class.generate_reference((created_at || Time.current).year)
  end
end
