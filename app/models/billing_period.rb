# The subscription periods of the full version (13 C: "monthly, quarterly and
# annual subscription options") with their current prices, which are admin
# master data (AppSetting price_monthly / price_quarterly / price_annual and
# subscription_currency). The monthly price is the reference for the
# monthly-equivalent price and the saving of the longer periods.
class BillingPeriod
  MONTHS = { "monthly" => 1, "quarterly" => 3, "annual" => 12 }.freeze
  KEYS = MONTHS.keys.freeze
  LABELS = { "monthly" => "Monthly", "quarterly" => "Quarterly", "annual" => "Annual" }.freeze

  attr_reader :key

  def self.all = KEYS.map { |key| new(key) }

  def self.find(key)
    KEYS.include?(key.to_s) ? new(key.to_s) : nil
  end

  def self.currency = AppSetting.get(:subscription_currency)

  def initialize(key)
    raise ArgumentError, "unknown billing period #{key.inspect}" unless KEYS.include?(key)

    @key = key
  end

  def months = MONTHS.fetch(key)
  def label = LABELS.fetch(key)
  def currency = self.class.currency
  def duration = months == 1 ? "1 month" : "#{months} months"
  def to_param = key

  def price = BigDecimal(AppSetting.get(:"price_#{key}").to_s)

  # Price per month when paying for the whole period.
  def monthly_equivalent = (price / months).round(2)

  # What the same months would cost at the monthly price.
  def price_at_monthly_rate = BillingPeriod.new("monthly").price * months

  def savings = [price_at_monthly_rate - price, 0].max

  def savings_percent
    return 0 unless price_at_monthly_rate.positive?

    (savings / price_at_monthly_rate * 100).round
  end

  def ==(other) = other.is_a?(BillingPeriod) && other.key == key
  alias eql? ==

  def hash = key.hash
end
