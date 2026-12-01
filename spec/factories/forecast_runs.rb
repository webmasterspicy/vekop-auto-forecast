FactoryBot.define do
  factory :forecast_run do
    scenario
    user { scenario.user }
    horizon { 6 }
    status { "queued" }
    source { "web" }

    trait :finished do
      status { "finished" }
      started_at { 1.minute.ago }
      finished_at { Time.current }
    end
  end
end
