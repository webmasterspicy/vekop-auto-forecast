module SubscriptionsHelper
  PAYMENT_SETTINGS = %w[seller_name seller_address seller_tax_number bank_name bank_account bank_swift
                        payment_instructions].freeze

  # 99000 HUF -> "99 000 HUF"; 9.9 EUR -> "9.90 EUR"
  def self.money(amount, currency)
    return "" if amount.nil?

    amount = amount.to_d
    if amount.frac.zero?
      number = amount.to_i
    else
      number = format("%.2f", amount)
    end
    "#{ActiveSupport::NumberHelper.number_to_delimited(number, delimiter: ' ')} #{currency}"
  end

  def money(amount, currency) = SubscriptionsHelper.money(amount, currency)

  def subscription_status_label(subscription)
    css = { "pending_payment" => "warning", "active" => "success", "expired" => "default",
            "cancelled" => "default" }.fetch(subscription.status, "default")
    text = subscription.upcoming? ? "Paid, starts #{l subscription.starts_on}" : subscription.status_label
    content_tag(:span, text, class: "label label-#{css}")
  end

  def subscription_validity(subscription)
    return "–" unless subscription.starts_on

    "#{l subscription.starts_on} – #{l subscription.ends_on}"
  end

  def payment_settings
    PAYMENT_SETTINGS.index_with { |key| AppSetting.get(key).to_s.strip }
  end
end
