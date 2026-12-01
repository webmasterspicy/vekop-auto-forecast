require "rails_helper"

# Pages and exports of plans that have no data or no forecast yet must render
# (a new plan is in this state until its first upload and run).
RSpec.describe "Plans without data or forecast" do
  let(:user) { create(:user, :full) }
  let(:empty_plan) { create(:scenario, user: user, name: "Empty plan") }
  let(:unforecast_plan) { create(:scenario, user: user, name: "Not forecast") }

  before do
    sign_in user
    create(:product, :short_8, scenario: unforecast_plan, code: "P-1")
  end

  it "renders the plan, report and group pages" do
    [empty_plan, unforecast_plan].each do |plan|
      group = create(:product_group, scenario: plan)

      [scenario_path(plan), scenario_report_path(plan), scenario_product_groups_path(plan),
       scenario_product_group_path(plan, group), new_scenario_upload_path(plan)].each do |path|
        get path
        expect(response).to have_http_status(:ok), "GET #{path} answered #{response.status}"
      end
    end
  end

  it "exports CSV and Excel files" do
    [empty_plan, unforecast_plan].each do |plan|
      [scenario_report_path(plan, format: :csv), scenario_report_path(plan, format: :xlsx),
       scenario_export_plan_path(plan), scenario_export_raw_path(plan), scenario_export_forecast_path(plan)].each do |path|
        get path
        expect(response).to have_http_status(:ok), "GET #{path} answered #{response.status}"
      end
    end
  end

  it "shows the dashboard, the reporting list and a finished run" do
    run = run_forecast!(unforecast_plan)

    get root_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Not forecast")

    get reporting_path
    expect(response).to have_http_status(:ok)

    get scenario_forecast_run_path(unforecast_plan, run)
    expect(response).to have_http_status(:ok)
  end

  it "shows the aggregated forecast of a group with a sub-group" do
    food = create(:product_group, scenario: unforecast_plan, code: "FOOD")
    dairy = create(:product_group, scenario: unforecast_plan, code: "DAIRY", parent: food)
    unforecast_plan.products.first.update!(product_group: dairy)
    run_forecast!(unforecast_plan)

    get scenario_product_group_path(unforecast_plan, food)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("P-1")
  end
end
