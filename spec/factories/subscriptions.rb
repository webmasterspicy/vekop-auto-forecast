FactoryBot.define do
  # An order waiting for payment at the default prices; :active / :expired /
  # :cancelled for the later states. create(:subscription, :active, paid_on: ...)
  factory :subscription do
    association :user, :with_profile
    period { "monthly" }
    months { BillingPeriod::MONTHS.fetch(period) }
    amount { { "monthly" => 9_900, "quarterly" => 26_900, "annual" => 99_000 }.fetch(period) }
    currency { "HUF" }
    status { "pending_payment" }
    payment_due_on { Date.current + 8 }

    trait :quarterly do
      period { "quarterly" }
    end

    trait :annual do
      period { "annual" }
    end

    trait :active do
      status { "active" }
      paid_on { Date.current - 10 }
      starts_on { paid_on }
      ends_on { starts_on.advance(months: months) - 1 }
    end

    trait :expired do
      active
      status { "expired" }
      paid_on { Date.current.advance(months: -months) - 10 }
      expired_at { 9.days.ago }
    end

    trait :cancelled do
      status { "cancelled" }
      cancelled_at { Time.current }
    end
  end
end
