require "rails_helper"

# "Set the basic parameters that influence the forecast, with per-product and
# combined parameterisation" (application 8.2 B): fixed method and history start.
RSpec.describe "Forecast parameters in forecast runs" do
  let(:full) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: full, horizon: 6) }
  let(:group) { create(:product_group, scenario: scenario, code: "G1") }
  let!(:product) { create(:product, :seasonal_36, scenario: scenario, product_group: group) }

  def result_for(run, item = product) = run.forecast_results.find_by!(product: item)

  it "selects automatically by default" do
    result = result_for(run_forecast!(scenario))

    expect(result.method_source).to eq("auto")
    expect(result.history_start).to be_nil
    expect(result.observations_count).to eq(36)
  end

  it "uses the product's fixed method" do
    product.update!(method_setting: "ses")
    result = result_for(run_forecast!(scenario))

    expect(result.method).to eq("ses")
    expect(result.method_source).to eq("user")
    expect(result.candidates.count { |c| c[:selected] }).to eq(1)
  end

  it "inherits the method from the group when the product is on Auto" do
    group.update!(method_setting: "holt")
    expect(product.effective_method).to eq("holt")

    expect(result_for(run_forecast!(scenario)).method).to eq("holt")
  end

  it "falls back and explains when the fixed method does not fit the series" do
    short = create(:product, :short_8, scenario: scenario, method_setting: "holt_winters")
    result = result_for(run_forecast!(scenario), short)

    expect(result.method_source).to eq("fallback")
    expect(result.method_note).to include("Holt-Winters")
  end

  it "ignores actuals before the history start, inherited from the group" do
    group.update!(history_start: Date.new(2023, 1, 1))
    result = result_for(run_forecast!(scenario))

    expect(result.history_start).to eq(Date.new(2023, 1, 1))
    expect(result.observations_count).to eq(24)
    # the forecast still starts after the last actual
    expect(result.forecast_values.first.period).to eq(Date.new(2025, 1, 1))
  end

  it "keeps demo forecasts fully automatic" do
    demo = create(:user, :demo)
    demo_plan = create(:scenario, user: demo, horizon: 6)
    item = create(:product, :seasonal_36, scenario: demo_plan, method_setting: "ses", history_start: Date.new(2024, 1, 1))
    result = result_for(run_forecast!(demo_plan), item)

    expect(result.method_source).to eq("auto")
    expect(result.history_start).to be_nil
    expect(result.observations_count).to eq(36)
  end

  it "copies the parameters with the hierarchy" do
    product.update!(method_setting: "ses", history_start: Date.new(2023, 1, 1))
    group.update!(method_setting: "holt")
    copy = ScenarioCopier.new(scenario, name: "Copy").call

    expect(copy.products.first).to have_attributes(method_setting: "ses", history_start: Date.new(2023, 1, 1))
    expect(copy.product_groups.first.method_setting).to eq("holt")
  end

  it "validates the method setting" do
    product.method_setting = "arima"
    expect(product).not_to be_valid
  end
end
