require "rails_helper"

RSpec.describe "API v1 plans, products and groups" do
  let(:user) { create(:user, :full, :with_api_token) }
  let(:headers) { api_headers(user) }
  let(:plan) { create(:scenario, user: user, name: "Sales plan", horizon: 6) }
  let(:food) { create(:product_group, scenario: plan, code: "FOOD", name: "Food") }
  let(:dairy) { create(:product_group, scenario: plan, code: "DAIRY", name: "Dairy", parent: food) }
  let!(:milk) { create(:product, :seasonal_36, scenario: plan, code: "M-1", name: "Milk", product_group: dairy) }
  let!(:bar) { create(:product, :too_short, scenario: plan, code: "S-1", name: "Protein bar") }
  let(:other_plan) { create(:scenario, name: "Not mine") }

  describe "GET /api/v1/plans" do
    it "lists the user's plans with their latest forecast" do
      run = run_forecast!(plan)
      create(:scenario, :archived, user: user, name: "Archived plan")
      other_plan

      get api_v1_plans_path, headers: headers

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json.map { |p| p["name"] }).to eq(["Sales plan", "Archived plan"])
      expect(json.first).to include("id" => plan.id, "status" => "active", "horizon" => 6, "products" => 2,
                                    "last_forecast_id" => run.id, "last_forecast_at" => run.finished_at.iso8601)
      expect(json.second).to include("status" => "archived", "last_forecast_id" => nil)
    end
  end

  describe "GET /api/v1/plans/:id/export" do
    before { run_forecast!(plan) }

    it "returns the plan data as JSON" do
      get export_api_v1_plan_path(plan), headers: headers

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json).to include("id" => plan.id, "name" => "Sales plan")
      products = json["products"].index_by { |p| p["code"] }
      expect(products.keys).to eq(%w[M-1 S-1])
      expect(products["M-1"]).to include("group_code" => "DAIRY", "method" => "decomposition",
                                         "traffic_light" => "green")
      expect(products["M-1"]["actuals"].size).to eq(36)
      expect(products["M-1"]["actuals"].first).to eq("period" => "2022-01", "value" => 80.0)
      expect(products["M-1"]["plan"].size).to eq(6)
      expect(products["M-1"]["plan"].first.keys).to eq(%w[period engine user plan trend_break])
      expect(products["S-1"]["method"]).to be_nil
      expect(products["S-1"]["plan"].map { |row| row["engine"] }).to all(be_nil)
    end

    it "returns the plan data as CSV" do
      get export_api_v1_plan_path(plan, format: :csv), headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      rows = CSV.parse(response.body, headers: true)
      expect(rows.headers.first(5)).to eq(%w[product_code product_name group_code period type])
      expect(rows.count { |row| row["product_code"] == "M-1" && row["type"] == "forecast" }).to eq(6)
    end

    it "answers 404 for another user's plan" do
      get export_api_v1_plan_path(other_plan), headers: headers

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("error" => "Not found")
    end
  end

  describe "GET /api/v1/products" do
    it "lists the plan's products" do
      get api_v1_products_path, params: { plan_id: plan.id }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq([
        { "code" => "M-1", "name" => "Milk", "group_code" => "DAIRY", "unit" => nil, "seasonality" => "auto",
          "method_setting" => "auto", "history_start" => nil,
          "observations" => 36, "first_period" => "2022-01", "last_period" => "2024-12" },
        { "code" => "S-1", "name" => "Protein bar", "group_code" => nil, "unit" => nil, "seasonality" => "auto",
          "method_setting" => "auto", "history_start" => nil,
          "observations" => 2, "first_period" => "2024-11", "last_period" => "2024-12" }
      ])
    end

    it "needs a plan_id" do
      get api_v1_products_path, headers: headers

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "answers 404 for another user's plan" do
      get api_v1_products_path, params: { plan_id: other_plan.id }, headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /api/v1/groups" do
    it "lists the groups and the hierarchy" do
      get api_v1_groups_path, params: { plan_id: plan.id }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq([
        { "code" => "DAIRY", "name" => "Dairy", "parent_code" => "FOOD", "seasonality" => "auto",
          "product_codes" => ["M-1"] },
        { "code" => "FOOD", "name" => "Food", "parent_code" => nil, "seasonality" => "auto", "product_codes" => [] }
      ])
    end

    it "answers 404 for another user's plan" do
      get api_v1_groups_path, params: { plan_id: other_plan.id }, headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
