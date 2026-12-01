require "rails_helper"

RSpec.describe "Products and the graphical planner" do
  let(:user) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: user, horizon: 6) }
  let!(:product) { create(:product, :seasonal_36, scenario: scenario, code: "P-1") }

  before { sign_in user }

  def forecast_row(json, period) = json["forecast"].find { |row| row["period"] == period }

  context "with a forecast" do
    before { run_forecast!(scenario, horizon: 6) }

    it "shows the product page" do
      get scenario_product_path(scenario, product)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("P-1")
    end

    it "returns the plan data as JSON" do
      get plan_scenario_product_path(scenario, product, format: :json)

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["product"]).to include("id" => product.id, "code" => "P-1")
      expect(json["status"]).to eq("ok")
      expect(json["history"].size).to eq(36)
      expect(json["forecast"].map { |row| row["period"] })
        .to eq(%w[2025-01 2025-02 2025-03 2025-04 2025-05 2025-06])
      expect(json["forecast"].first.keys).to include("engine", "user", "plan", "trend", "is_break", "segment")
      expect(json["seasonal_indices"].size).to eq(12)
      expect(json["totals"]["plan"]).to be_within(0.01).of(json["totals"]["engine"])
    end

    it "applies a full user's correction and returns the recalculated plan" do
      patch plan_scenario_product_path(scenario, product),
            params: { op: "set_value", period: "2025-02", value: "123.5" }, as: :json

      expect(response).to have_http_status(:ok)
      expect(forecast_row(response.parsed_body, "2025-02")).to include("user" => 123.5, "plan" => 123.5)
      value = scenario.result_for(product).forecast_values.find_by!(period: Date.new(2025, 2, 1))
      expect(value.user_value).to eq(123.5)
    end

    it "sets a trend break and a trend line" do
      patch plan_scenario_product_path(scenario, product), params: { op: "toggle_break", period: "2025-03" }, as: :json
      expect(forecast_row(response.parsed_body, "2025-03")["is_break"]).to be(true)

      patch plan_scenario_product_path(scenario, product),
            params: { op: "set_trend", period: "2025-03", start_value: 200, end_value: 260 }, as: :json

      json = response.parsed_body
      expect(response).to have_http_status(:ok)
      expect(json["segments"].last).to include("from" => "2025-03", "to" => "2025-06", "is_break" => true)
      expect(json["segments"].last["start_trend"]).to be_within(0.01).of(200)
      expect(json["segments"].last["end_trend"]).to be_within(0.01).of(260)
    end

    it "reports invalid corrections as 422 JSON" do
      patch plan_scenario_product_path(scenario, product), params: { op: "explode" }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq("error" => "Unknown operation \"explode\"")
    end

    it "refuses corrections on an archived plan" do
      scenario.archive!

      patch plan_scenario_product_path(scenario, product), params: { op: "reset" }, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body["error"]).to start_with("Archived plans are read-only")
    end

    context "as a demo user" do
      let(:user) { create(:user, :demo) }

      it "can read the plan but not correct it (403 JSON)" do
        get plan_scenario_product_path(scenario, product, format: :json)
        expect(response).to have_http_status(:ok)

        patch plan_scenario_product_path(scenario, product),
              params: { op: "set_value", period: "2025-02", value: "1" }, as: :json

        expect(response).to have_http_status(:forbidden)
        expect(response.parsed_body["error"]).to eq(
          "This feature is part of the full version. Complete your profile and request an upgrade."
        )
        expect(scenario.result_for(product).forecast_values.map(&:user_value)).to all(be_nil)
      end
    end
  end

  context "without a forecast" do
    it "has no plan data yet" do
      get plan_scenario_product_path(scenario, product, format: :json)
      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("error" => "No forecast yet")

      patch plan_scenario_product_path(scenario, product), params: { op: "reset" }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq("error" => "Run the forecast first")
    end

    it "still shows the product page" do
      get scenario_product_path(scenario, product)

      expect(response).to have_http_status(:ok)
    end
  end

  it "assigns the product to a group and a unit" do
    group = create(:product_group, scenario: scenario, code: "BEV")
    unit = Unit.create!(code: "pcs", name: "Pieces")

    patch scenario_product_path(scenario, product), params: { product: { product_group_id: group.id, unit_id: unit.id } }

    expect(response).to redirect_to(scenario_product_path(scenario, product))
    expect(product.reload).to have_attributes(product_group: group, unit: unit)
  end

  describe "seasonality form" do
    def submit(**params)
      patch seasonality_scenario_product_path(scenario, product), params: params
    end

    it "normalises the user's indices to a mean of 1" do
      submit(seasonality_setting: "seasonal", use_indices: "1", indices: (1..12).map(&:to_s))

      indices = product.reload.own_user_indices
      expect(product.seasonality_setting).to eq("seasonal")
      expect(indices.size).to eq(12)
      expect(indices.sum / 12).to be_within(1e-4).of(1.0)
      expect(indices.first).to be_within(1e-5).of(1 / 6.5)
      expect(indices.last).to be_within(1e-5).of(12 / 6.5)
      expect(flash[:notice]).to start_with("Seasonal settings have been saved")
    end

    it "accepts decimal commas" do
      submit(seasonality_setting: "seasonal", use_indices: "1", indices: Array.new(6, "0,5") + Array.new(6, "1,5"))

      expect(product.reload.own_user_indices).to eq(Array.new(6, 0.5) + Array.new(6, 1.5))
    end

    it "only changes the setting when no indices are used" do
      product.update_seasonality!(setting: "seasonal", indices: Array.new(12, 1.0))

      submit(seasonality_setting: "non_seasonal", use_indices: "0")

      expect(product.reload.seasonality_setting).to eq("non_seasonal")
      expect(product.own_user_indices).to be_nil
    end

    it "rejects indices without the seasonal setting or with missing values" do
      submit(seasonality_setting: "auto", use_indices: "1", indices: Array.new(12, "1"))
      expect(flash[:alert]).to eq("User indices need the \"Seasonal\" setting")

      submit(seasonality_setting: "seasonal", use_indices: "1", indices: Array.new(11, "1") + ["0"])
      expect(flash[:alert]).to eq("Enter 12 positive monthly indices (e.g. 0.85, 1.10)")

      expect(product.reload.seasonality_setting).to eq("auto")
    end

    context "as a demo user" do
      let(:user) { create(:user, :demo) }

      it "is not available (full version only)" do
        submit(seasonality_setting: "seasonal", use_indices: "0")

        expect(flash[:alert]).to start_with("This feature is part of the full version")
        expect(product.reload.seasonality_setting).to eq("auto")
      end
    end
  end
end
