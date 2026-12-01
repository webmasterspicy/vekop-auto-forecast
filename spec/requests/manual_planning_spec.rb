require "rails_helper"

# "Through the interface the user can also plan manually" (application 8.2 C):
# products added by hand, actuals edited by hand, forecast settings.
RSpec.describe "Manual planning" do
  let(:user) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: user, horizon: 6) }

  before { sign_in user }

  describe "adding a product" do
    it "creates a product and opens its actuals" do
      group = create(:product_group, scenario: scenario)
      post scenario_products_path(scenario), params: { product: { code: "NEW-1", name: "New launch", product_group_id: group.id } }

      product = scenario.products.find_by!(code: "NEW-1")
      expect(product.product_group).to eq(group)
      expect(response).to redirect_to(scenario_product_observations_path(scenario, product))
    end

    it "re-renders with errors" do
      post scenario_products_path(scenario), params: { product: { code: "", name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "keeps the demo tier to one product per plan" do
      demo = create(:user, :demo)
      plan = create(:scenario, user: demo)
      sign_in demo
      get new_scenario_product_path(plan)
      expect(response).to have_http_status(:ok)

      create(:product, scenario: plan)
      post scenario_products_path(plan), params: { product: { code: "X", name: "X" } }
      expect(plan.products.count).to eq(1)
    end

    it "is not possible on an archived plan" do
      scenario.archive!
      post scenario_products_path(scenario), params: { product: { code: "X", name: "X" } }

      expect(scenario.products.count).to eq(0)
    end

    it "lets a product without actuals be planned by hand after a run" do
      product = create(:product, scenario: scenario)
      run = run_forecast!(scenario)
      result = run.forecast_results.find_by!(product: product)

      expect(result.status).to eq("manual_required")
      expect(result.forecast_values.size).to eq(6)

      patch plan_scenario_product_path(scenario, product, format: :json),
            params: { op: "set_value", period: result.forecast_values.first.period.strftime("%Y-%m"), value: "250" }
      expect(response.parsed_body["forecast"].first["plan"]).to eq(250.0)
    end
  end

  describe "editing actuals" do
    let!(:product) { create(:product, scenario: scenario, values: [10, 20, 30, 40], start: Date.new(2024, 1, 1)) }

    def values_now = product.observations.reload.map { |o| [o.period.strftime("%Y-%m"), o.value.to_f, o.interpolated] }

    it "lists the actuals" do
      get scenario_product_observations_path(scenario, product)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("2024-04")
    end

    it "adds a month and fills the gap before it by interpolation" do
      post scenario_product_observations_path(scenario, product), params: { period: "2024-06", value: "60" }

      expect(values_now.last(3)).to eq([["2024-04", 40.0, false], ["2024-05", 50.0, true], ["2024-06", 60.0, false]])
    end

    it "rejects an invalid month or value" do
      post scenario_product_observations_path(scenario, product), params: { period: "2024/06", value: "x" }

      expect(flash[:alert]).to include("YYYY-MM")
      expect(product.observations.count).to eq(4)
    end

    it "changes and removes months from the table; a removed inner month is interpolated" do
      patch update_all_scenario_product_observations_path(scenario, product),
            params: { values: { "2024-01" => "12", "2024-02" => "", "2024-04" => "" } }

      expect(values_now).to eq([["2024-01", 12.0, false], ["2024-02", 21.0, true], ["2024-03", 30.0, false]])
    end

    it "reports values that are not numbers" do
      patch update_all_scenario_product_observations_path(scenario, product), params: { values: { "2024-01" => "abc" } }

      expect(flash[:alert]).to include("not a number")
      expect(values_now.first[1]).to eq(10.0)
    end

    it "is read-only on an archived plan" do
      scenario.archive!
      post scenario_product_observations_path(scenario, product), params: { period: "2024-05", value: "50" }

      expect(product.observations.count).to eq(4)
    end
  end

  describe "forecast settings" do
    let!(:product) { create(:product, :seasonal_36, scenario: scenario) }

    it "saves method and history start with the seasonality" do
      patch seasonality_scenario_product_path(scenario, product),
            params: { seasonality_setting: "auto", method_setting: "holt", history_start: "2023-03" }

      expect(product.reload).to have_attributes(method_setting: "holt", history_start: Date.new(2023, 3, 1))
    end

    it "clears the history start when the field is emptied" do
      product.update!(history_start: Date.new(2023, 1, 1))
      patch seasonality_scenario_product_path(scenario, product),
            params: { seasonality_setting: "auto", method_setting: "auto", history_start: "" }

      expect(product.reload.history_start).to be_nil
    end

    it "rejects an unknown method" do
      patch seasonality_scenario_product_path(scenario, product),
            params: { seasonality_setting: "auto", method_setting: "magic" }

      expect(flash[:alert]).to eq("Unknown forecast method")
      expect(product.reload.method_setting).to eq("auto")
    end

    it "sets group parameters" do
      group = create(:product_group, scenario: scenario)
      patch seasonality_scenario_product_group_path(scenario, group),
            params: { seasonality_setting: "seasonal", method_setting: "decomposition", history_start: "2022-06" }

      expect(group.reload).to have_attributes(seasonality_setting: "seasonal", method_setting: "decomposition",
                                              history_start: Date.new(2022, 6, 1))
    end
  end

  describe "product page" do
    let!(:product) { create(:product, :seasonal_36, scenario: scenario, method_setting: "ses") }

    it "explains the forecast in plain words and shows that the method was set by the user" do
      run_forecast!(scenario)
      get scenario_product_path(scenario, product)

      expect(response.body).to include("The forecast in plain words")
      expect(response.body).to include("as fixed in the forecast settings")
      expect(response.body).to include("set by you")
    end

    it "shows the plan summary on the plan page" do
      run_forecast!(scenario)
      get scenario_path(scenario)

      expect(response.body).to include("Plan summary")
    end

    it "offers a trend line over the whole forecast" do
      run_forecast!(scenario)
      get plan_scenario_product_path(scenario, product, format: :json)

      lead = response.parsed_body["lead_trend"]
      expect(lead).to include("from" => "2025-01", "to" => "2025-06")
      expect(lead["start_trend"]).to be_a(Numeric)
    end
  end
end
