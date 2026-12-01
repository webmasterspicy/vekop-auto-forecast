FactoryBot.define do
  factory :product do
    scenario
    sequence(:code) { |n| "P-#{100 + n}" }
    sequence(:name) { |n| "Product #{n}" }

    # Monthly actuals: create(:product, values: [10, 12, 11], start: Date.new(2024, 1, 1))
    transient do
      values { [] }
      start { Date.new(2022, 1, 1) }
    end

    after(:create) do |product, context|
      next if context.values.empty?

      rows = context.values.each_with_index.map do |value, i|
        { product_id: product.id, period: context.start.beginning_of_month >> i, value: value, interpolated: false }
      end
      Observation.insert_all(rows, record_timestamps: false)
      product.observations.reset
    end

    # 36 months (2022-01 .. 2024-12) with a trend and a clear seasonal pattern
    trait :seasonal_36 do
      values { SeriesSpecHelpers.seasonal_values(36) }
    end

    # 8 months (2024-05 .. 2024-12): the "short" length category
    trait :short_8 do
      values { [120, 125, 123, 130, 128, 135, 133, 140] }
      start { Date.new(2024, 5, 1) }
    end

    # 2 months (2024-11 .. 2024-12): too short for an automatic forecast
    trait :too_short do
      values { [50, 55] }
      start { Date.new(2024, 11, 1) }
    end
  end

  factory :observation do
    product
    period { Date.new(2024, 1, 1) }
    value { 100 }
  end
end
