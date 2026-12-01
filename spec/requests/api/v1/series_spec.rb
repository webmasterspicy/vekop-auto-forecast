require "rails_helper"

RSpec.describe "API v1 POST /api/v1/series" do
  let(:user) { create(:user, :full, :with_api_token) }
  let(:headers) { api_headers(user) }
  let(:plan) { create(:scenario, user: user) }
  let(:rows) { series_rows(code: "P-100", name: "Water", values: seasonal_values(8), group: "BEV") }

  def post_series(body)
    post api_v1_series_index_path, params: body, headers: headers, as: :json
  end

  it "loads the rows into the plan (201 with counts)" do
    post_series(plan_id: plan.id, data: rows)

    expect(response).to have_http_status(:created)
    json = response.parsed_body
    expect(json).to include("plan_id" => plan.id, "rows_received" => 8, "rows_loaded" => 8, "rows_rejected" => 0,
                            "products_created" => 1, "products_updated" => 0, "months_interpolated" => 0,
                            "issues" => [])
    expect(json["series"].first).to include("code" => "P-100", "length" => 8, "category" => "short")

    product = plan.products.find_by!(code: "P-100")
    expect(product.series_values).to eq(seasonal_values(8))
    expect(product.product_group.code).to eq("BEV")
  end

  it "appends to existing data and fills gaps" do
    post_series(plan_id: plan.id, data: rows)
    later = series_rows(code: "P-100", name: "Water", values: [200], start: Date.new(2022, 11, 1))

    post_series(plan_id: plan.id, data: later)

    expect(response.parsed_body).to include("products_created" => 0, "products_updated" => 1,
                                            "months_interpolated" => 2)
    expect(plan.products.first.observations.count).to eq(11)
  end

  it "replaces the plan's data in replace mode" do
    create(:product, :short_8, scenario: plan, code: "OLD")

    post_series(plan_id: plan.id, mode: "replace", data: rows)

    expect(plan.products.pluck(:code)).to eq(%w[P-100])
  end

  it "loads the valid rows and reports the rejected ones" do
    bad = { product_code: "P-100", product_name: "Water", period: "2023-13", value: "x" }

    post_series(plan_id: plan.id, data: rows + [bad])

    expect(response).to have_http_status(:created)
    json = response.parsed_body
    expect(json).to include("rows_received" => 9, "rows_loaded" => 8, "rows_rejected" => 1)
    expect(json["issues"]).to include(include("row" => 9, "column" => "period", "severity" => "error"),
                                      include("row" => 9, "column" => "value", "severity" => "error"))
  end

  it "answers 422 with the issues when no row can be loaded" do
    post_series(plan_id: plan.id, data: [{ product_code: "", product_name: "Water", period: "2024-01", value: 1 }])

    expect(response).to have_http_status(:unprocessable_content)
    json = response.parsed_body
    expect(json).to include("error" => "No rows could be loaded", "plan_id" => plan.id)
    expect(json["issues"]).to eq([{ "row" => 1, "column" => "product_code", "severity" => "error",
                                    "message" => "is empty" }])
    expect(plan.products).to be_empty
  end

  it "creates a new plan from plan_name" do
    expect { post_series(plan_name: "ERP import", data: rows) }.to change(user.scenarios, :count).by(1)

    new_plan = user.scenarios.find_by!(name: "ERP import")
    expect(response).to have_http_status(:created)
    expect(response.parsed_body["plan_id"]).to eq(new_plan.id)
    expect(new_plan.horizon).to eq(12)
    expect(new_plan.products.count).to eq(1)
  end

  it "does not create a plan from plan_name when no row can be loaded" do
    bad = [{ product_code: "", product_name: "X", period: "2026-01", value: 1 }]
    expect { post_series(plan_name: "ERP import", data: bad) }.not_to change(Scenario, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["plan_id"]).to be_nil
  end

  it "answers 409 for an archived plan" do
    plan.archive!

    post_series(plan_id: plan.id, data: rows)

    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body).to eq("error" => "The plan is archived (read-only)")
    expect(plan.products).to be_empty
  end

  it "answers 422 without a plan" do
    post_series(data: rows)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body).to eq("error" => "plan_id or plan_name is required")
  end

  it "answers 422 without data or with data that is not a list" do
    post_series(plan_id: plan.id)
    expect(response).to have_http_status(:unprocessable_content)

    post_series(plan_id: plan.id, data: { product_code: "P-1" })
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body).to eq("error" => "data must be an array of rows")
  end

  it "answers 404 for another user's plan" do
    post_series(plan_id: create(:scenario).id, data: rows)

    expect(response).to have_http_status(:not_found)
  end
end
