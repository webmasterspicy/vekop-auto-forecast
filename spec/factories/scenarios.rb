FactoryBot.define do
  factory :scenario do
    user
    sequence(:name) { |n| "Plan #{n}" }
    horizon { 12 }
    status { "active" }

    trait :archived do
      status { "archived" }
      archived_at { Time.current }
    end
  end
end
