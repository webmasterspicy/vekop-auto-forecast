require "rails_helper"

RSpec.describe ScenarioCopier do
  let(:user) { create(:user, :full) }
  let(:source) { create(:scenario, user: user, name: "Sales plan 2026", description: "Turnover", horizon: 9) }
  let(:indices) { Array.new(12) { |i| i < 6 ? 0.9 : 1.1 } }

  before do
    food = create(:product_group, scenario: source, code: "FOOD", name: "Food")
    dairy = create(:product_group, scenario: source, code: "DAIRY", name: "Dairy", parent: food)
    food.update_seasonality!(setting: "seasonal", indices: indices)
    milk = create(:product, scenario: source, code: "M-1", name: "Milk", product_group: dairy,
                            values: [10, 11, 12], start: Date.new(2024, 1, 1))
    milk.update_seasonality!(setting: "seasonal", indices: indices)
    create(:product, scenario: source, code: "W-1", name: "Water", values: [5, 6], start: Date.new(2024, 2, 1))
    create(:observation, product: milk, period: Date.new(2024, 4, 1), value: 13, interpolated: true)
    finished_run(source)
  end

  def copy(**options)
    described_class.new(source, name: "Sales plan 2027", **options).call
  end

  it "copies data and hierarchy into a new plan of the same user" do
    plan = copy

    expect(plan).to be_persisted
    expect(plan).to be_active
    expect(plan.user).to eq(user)
    expect(plan.name).to eq("Sales plan 2027")
    expect(plan.description).to eq("Turnover")
    expect(plan.horizon).to eq(9)
    expect(plan.copied_from).to eq(source)
    expect(plan.forecast_runs).to be_empty

    groups = plan.product_groups.index_by(&:code)
    expect(groups.keys).to eq(%w[DAIRY FOOD])
    expect(groups["DAIRY"].parent).to eq(groups["FOOD"])
    expect(groups["FOOD"].own_user_indices).to eq(indices)

    milk = plan.products.find_by!(code: "M-1")
    expect(milk.name).to eq("Milk")
    expect(milk.product_group).to eq(groups["DAIRY"])
    expect(milk.seasonality_setting).to eq("seasonal")
    expect(milk.own_user_indices).to eq(indices)
    expect(milk.observations.map { |o| [o.period.month, o.value.to_f, o.interpolated] })
      .to eq([[1, 10.0, false], [2, 11.0, false], [3, 12.0, false], [4, 13.0, true]])
    expect(plan.products.pluck(:code)).to eq(%w[M-1 W-1])
    expect(source.reload).to be_active
  end

  it "copies the data without the hierarchy" do
    plan = copy(with_hierarchy: false)

    expect(plan.product_groups).to be_empty
    milk = plan.products.find_by!(code: "M-1")
    expect(milk.product_group).to be_nil
    expect(milk.seasonality_setting).to eq("auto")
    expect(milk.own_user_indices).to be_nil
    expect(milk.observations.count).to eq(4)
  end

  it "copies the hierarchy without the data" do
    plan = copy(with_data: false)

    expect(plan.product_groups.pluck(:code)).to eq(%w[DAIRY FOOD])
    expect(plan.products).to be_empty
  end

  it "starts an empty plan with neither" do
    plan = copy(with_data: false, with_hierarchy: false)

    expect(plan.product_groups).to be_empty
    expect(plan.products).to be_empty
  end

  it "archives the source plan when asked" do
    plan = copy(archive_source: true)

    expect(source.reload).to be_archived
    expect(plan).to be_active
  end

  it "uses a new horizon when given" do
    expect(copy(horizon: 3).horizon).to eq(3)
  end

  it "creates nothing when the copy is invalid" do
    expect { described_class.new(source, name: "").call }.to raise_error(ActiveRecord::RecordInvalid)
    expect(user.scenarios.count).to eq(1)
  end
end
