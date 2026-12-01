FactoryBot.define do
  factory :user do
    sequence(:email) { |n| "user#{n}@example.com" }
    name { "Test User" }
    password { "password123" }
    password_confirmation { password }
    confirmed_at { Time.current }
    tier { "demo" }
    role { "user" }

    trait :demo do
      tier { "demo" }
    end

    trait :full do
      tier { "full" }
    end

    trait :admin do
      role { "admin" }
      tier { "full" }
    end

    trait :unconfirmed do
      confirmed_at { nil }
    end

    trait :disabled do
      disabled { true }
    end

    trait :with_profile do
      company { "Example Kft." }
      job_title { "Sales planner" }
      phone { "+36 1 555 0199" }
      company_address { "1111 Budapest, Teszt utca 1." }
      industry { "FMCG distribution" }
      company_size { "10-49" }
    end

    trait :with_api_token do
      after(:create) { |user| user.generate_api_token! }
    end
  end
end
