require "rails_helper"

RSpec.describe "API v1 forecasts" do
  let(:user) { create(:user, :full, :with_api_token) }
  let(:headers) { api_headers(user) }
  let(:plan) { create(:scenario, user: user, horizon: 12) }
  let!(:water) { create(:product, :seasonal_36, scenario: plan, code: "W-1", name: "Water") }
  let!(:bar) { create(:product, :too_short, scenario: plan, code: "S-1", name: "Protein bar") }

  def post_forecast(body)
    post api_v1_forecasts_path, params: body, headers: headers, as: :json
  end

  describe "POST /api/v1/forecasts" do
    it "queues a run (202) for every product" do
      expect { post_forecast(plan_id: plan.id, horizon: 6) }.to have_enqueued_job(ForecastRunJob)

      expect(response).to have_http_status(:accepted)
      run = plan.forecast_runs.first
      json = response.parsed_body
      expect(json).to include("id" => run.id, "plan_id" => plan.id, "status" => "queued", "horizon" => 6,
                              "source" => "api", "products_total" => 2, "job_id" => run.job_id)
      expect(json["status_url"]).to eq(api_v1_forecast_url(run))
      expect(run.product_ids).to eq([])
      expect(plan.reload.horizon).to eq(6)
    end

    it "uses the plan's horizon by default and can be limited to some products" do
      post_forecast(plan_id: plan.id, product_codes: ["W-1"])

      expect(response).to have_http_status(:accepted)
      run = plan.forecast_runs.first
      expect(run.horizon).to eq(12)
      expect(run.product_ids).to eq([water.id])
      expect(run.products_total).to eq(1)
    end

    it "answers 422 for a horizon outside 1..max_horizon" do
      [0, 25].each do |horizon|
        expect { post_forecast(plan_id: plan.id, horizon: horizon) }.not_to have_enqueued_job(ForecastRunJob)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body).to eq("error" => "horizon must be between 1 and 24")
      end
    end

    it "answers 422 for unknown product codes" do
      post_forecast(plan_id: plan.id, product_codes: %w[W-1 NOPE])

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq("error" => "Unknown product codes", "unknown" => ["NOPE"])
      expect(plan.forecast_runs).to be_empty
    end

    it "answers 422 for a plan without data" do
      post_forecast(plan_id: create(:scenario, user: user).id)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq("error" => "The plan has no data")
    end

    it "answers 409 for an archived plan and 404 for another user's plan" do
      plan.archive!
      post_forecast(plan_id: plan.id)
      expect(response).to have_http_status(:conflict)

      post_forecast(plan_id: create(:scenario).id)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /api/v1/forecasts/:id" do
    it "returns the status, and the results once the run has finished" do
      post_forecast(plan_id: plan.id, horizon: 6)
      run_id = response.parsed_body["id"]

      get api_v1_forecast_path(run_id), headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("id" => run_id, "status" => "queued", "progress" => 0)
      expect(response.parsed_body).not_to have_key("results")

      perform_enqueued_jobs(only: ForecastRunJob)
      get api_v1_forecast_path(run_id), headers: headers

      json = response.parsed_body
      expect(json).to include("status" => "finished", "progress" => 100, "products_done" => 2)
      results = json["results"].index_by { |r| r["product_code"] }
      expect(results.keys).to eq(%w[S-1 W-1])

      expect(results["W-1"]).to include("product_name" => "Water", "status" => "ok", "method" => "decomposition",
                                        "accuracy_metric" => "MAPE", "traffic_light" => "green", "seasonal" => true)
      expect(results["W-1"]["accuracy"]).to be_between(0, 10)
      expect(results["W-1"]["candidates"].map { |c| c["method"] }).to include("ses", "decomposition")
      expect(results["W-1"]["forecast"].map { |f| f["period"] })
        .to eq(%w[2025-01 2025-02 2025-03 2025-04 2025-05 2025-06])
      expect(results["W-1"]["forecast"].map { |f| f["value"] }).to all(be > 0)

      expect(results["S-1"]).to include("status" => "manual_required", "method" => nil, "accuracy" => nil)
      expect(results["S-1"]["forecast"].map { |f| f["value"] }).to all(be_nil)
    end

    it "includes the user's corrections in the plan values" do
      run = run_forecast!(plan, user: user, horizon: 3)
      result = run.forecast_results.find_by!(product: water)
      result.forecast_values.first.update!(user_value: 999)

      get api_v1_forecast_path(run), headers: headers

      forecast = response.parsed_body["results"].find { |r| r["product_code"] == "W-1" }["forecast"]
      expect(forecast.first).to include("period" => "2025-01", "plan" => 999.0)
      expect(forecast.first["value"]).not_to eq(999.0)
    end

    it "answers 404 for another user's run" do
      other_run = create(:forecast_run, scenario: create(:scenario))

      get api_v1_forecast_path(other_run), headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
