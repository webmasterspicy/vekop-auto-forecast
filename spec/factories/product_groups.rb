FactoryBot.define do
  factory :product_group do
    scenario
    sequence(:code) { |n| "G-#{n}" }
    name { "Group #{code}" }
  end
end
