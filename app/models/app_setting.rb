# Key/value master data edited by admins: period settings and the default
# parameters of the forecasting module; subscription prices and the payment
# details printed on the pro-forma invoice (section "Subscription").
class AppSetting < ApplicationRecord
  Definition = Struct.new(:key, :type, :default, :label, :hint, :range, :section, keyword_init: true)
  SUBSCRIPTION = "Subscription and payment".freeze

  DEFINITIONS = [
    Definition.new(key: "default_horizon", type: :integer, default: 12, range: 1..24,
                   label: "Default forecast horizon (months)",
                   hint: "Pre-filled on new plans and forecast runs."),
    Definition.new(key: "max_horizon", type: :integer, default: 24, range: 1..24,
                   label: "Maximum forecast horizon (months)",
                   hint: "Upper limit users can choose. The engine supports at most 24 months."),
    Definition.new(key: "demo_max_products", type: :integer, default: 1, range: 1..10,
                   label: "Product series per plan on the demo tier",
                   hint: "The demo tier is limited to one product series per plan."),
    Definition.new(key: "accuracy_green_below", type: :decimal, default: 10, range: 0..100,
                   label: "Accuracy indicator: green below (%)",
                   hint: "Hold-out MAPE below this value is shown green."),
    Definition.new(key: "accuracy_amber_below", type: :decimal, default: 25, range: 0..100,
                   label: "Accuracy indicator: amber below (%)",
                   hint: "Between the green limit and this value is amber; above it is red."),
    Definition.new(key: "fiscal_year_start_month", type: :integer, default: 1, range: 1..12,
                   label: "First month of the fiscal year",
                   hint: "Used for the default reporting interval."),
    Definition.new(key: "currency", type: :string, default: "HUF",
                   label: "Currency for turnover figures",
                   hint: "Shown next to turnover values in reports."),
    # ---- Subscription and payment (full version, paid by bank transfer) ----
    Definition.new(key: "subscription_currency", type: :string, default: "HUF", section: SUBSCRIPTION,
                   label: "Subscription currency",
                   hint: "Currency of the prices below, the pro-forma invoices and the orders."),
    Definition.new(key: "price_monthly", type: :decimal, default: 9_900, range: 0..100_000_000, section: SUBSCRIPTION,
                   label: "Price: monthly subscription",
                   hint: "Price of 1 month of the full version."),
    Definition.new(key: "price_quarterly", type: :decimal, default: 26_900, range: 0..100_000_000, section: SUBSCRIPTION,
                   label: "Price: quarterly subscription",
                   hint: "Price of 3 months. The pricing page shows the saving against 3 × the monthly price."),
    Definition.new(key: "price_annual", type: :decimal, default: 99_000, range: 0..100_000_000, section: SUBSCRIPTION,
                   label: "Price: annual subscription",
                   hint: "Price of 12 months. The pricing page shows the saving against 12 × the monthly price."),
    Definition.new(key: "payment_due_days", type: :integer, default: 8, range: 1..60, section: SUBSCRIPTION,
                   label: "Payment due (days after the order)",
                   hint: "Due date printed on the pro-forma invoice."),
    Definition.new(key: "seller_name", type: :string, default: "Spicy Analytics Kft.", section: SUBSCRIPTION,
                   label: "Seller name", hint: "Printed on the pro-forma invoice."),
    Definition.new(key: "seller_address", type: :string, default: "", section: SUBSCRIPTION,
                   label: "Seller address", hint: "Fill in: printed on the pro-forma invoice."),
    Definition.new(key: "seller_tax_number", type: :string, default: "", section: SUBSCRIPTION,
                   label: "Seller tax number", hint: "Fill in: printed on the pro-forma invoice."),
    Definition.new(key: "bank_name", type: :string, default: "", section: SUBSCRIPTION,
                   label: "Bank name", hint: "Fill in before taking orders: the bank of the account below."),
    Definition.new(key: "bank_account", type: :string, default: "", section: SUBSCRIPTION,
                   label: "Bank account number / IBAN",
                   hint: "Fill in before taking orders: customers transfer the subscription fee to this account."),
    Definition.new(key: "bank_swift", type: :string, default: "", section: SUBSCRIPTION,
                   label: "SWIFT / BIC", hint: "For transfers from abroad (optional)."),
    Definition.new(key: "payment_instructions", type: :text, section: SUBSCRIPTION,
                   default: "Please transfer the amount by the due date and quote the payment reference in the " \
                            "transfer comment. The full version is activated as soon as the payment arrives, and " \
                            "the invoice is sent by e-mail.",
                   label: "Payment instructions",
                   hint: "Shown on the pro-forma invoice and in the order e-mail.")
  ].index_by(&:key).freeze

  validates :key, presence: true, uniqueness: true, inclusion: { in: DEFINITIONS.keys }
  validate :value_in_range

  after_commit { self.class.reset_cache }

  def self.get(key)
    definition = DEFINITIONS.fetch(key.to_s)
    raw = cached_values[definition.key]
    raw.nil? ? definition.default : cast(definition, raw)
  end

  def self.set(key, value)
    setting = find_or_initialize_by(key: key.to_s)
    setting.value = value.to_s
    setting.save
    setting
  end

  def self.cast(definition, raw)
    case definition.type
    when :integer then Integer(raw, exception: false) || definition.default
    when :decimal then Float(raw, exception: false) || definition.default
    else raw
    end
  end

  def self.cached_values
    @cached_values ||= pluck(:key, :value).to_h
  end

  def self.reset_cache
    @cached_values = nil
  end

  def definition = DEFINITIONS[key]

  private

  def value_in_range
    return if definition.nil? || definition.range.nil?

    number = definition.type == :integer ? Integer(value.to_s, exception: false) : Float(value.to_s, exception: false)
    if number.nil?
      errors.add(:value, "must be a number")
    elsif !definition.range.cover?(number)
      errors.add(:value, "must be between #{definition.range.min} and #{definition.range.max}")
    end
  end
end
