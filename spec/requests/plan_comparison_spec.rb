require "rails_helper"
require "zip"

RSpec.describe "Plan comparison" do
  let(:xlsx) { "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" }
  let(:start) { Date.new(2025, 1, 1) }
  let(:user) { create(:user, :full) }
  let(:plan_a) { create(:scenario, user: user, name: "Sales plan 2025", horizon: 3) }
  let(:plan_b) { create(:scenario, :archived, user: user, name: "Optimistic plan", horizon: 3) }

  before do
    group_a = create(:product_group, scenario: plan_a, code: "BEV", name: "Beverages")
    water_a = create(:product, scenario: plan_a, code: "P-1", name: "Water", product_group: group_a, values: Array.new(12, 100), start: Date.new(2024, 1, 1))
    bar = create(:product, scenario: plan_a, code: "P-2", name: "Protein bar", values: Array.new(12, 10), start: Date.new(2024, 1, 1))
    run_a = finished_run(plan_a)
    add_result(run_a, water_a, start: start, engine: [100, 110, 120])
    add_result(run_a, bar, start: start, engine: [10, 10, 10])

    group_b = create(:product_group, scenario: plan_b, code: "BEV", name: "Beverages")
    water_b = create(:product, scenario: plan_b, code: "P-1", name: "Water", product_group: group_b, values: Array.new(12, 100), start: Date.new(2024, 1, 1))
    juice = create(:product, scenario: plan_b, code: "P-3", name: "Juice", product_group: group_b, values: Array.new(12, 50), start: Date.new(2024, 1, 1))
    run_b = finished_run(plan_b)
    add_result(run_b, water_b, start: start, engine: [120, 130, 140])
    add_result(run_b, juice, start: start, engine: [50, 50, 50])

    sign_in user
  end

  describe "choosing the plans" do
    it "shows the plan picker from the Reporting index and the report page" do
      get reporting_path
      expect(response.body).to include(plan_comparison_path, plan_comparison_path(a: plan_a))

      get scenario_report_path(plan_a)
      expect(response.body).to include("Compare with another plan", plan_comparison_path(a: plan_a))

      get plan_comparison_path(a: plan_a)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("choose two plans", "Optimistic plan", "Archived plans")
      expect(response.body).to include(%(<option selected="selected" value="#{plan_a.id}">Sales plan 2025</option>))
    end

    it "asks for two different plans" do
      get plan_comparison_path(a: plan_a, b: plan_a)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Choose two different plans")
      expect(response.body).not_to include("chart-comparison")
    end
  end

  describe "the comparison" do
    it "shows both plans' totals by group and by product with the difference and a chart" do
      get plan_comparison_path(a: plan_a, b: plan_b)

      expect(response).to have_http_status(:ok)
      body = response.body
      expect(body).to include("Sales plan 2025 vs Optimistic plan", "2025-01 – 2025-03", "chart-comparison")
      expect(body).to include("P-1", "P-2", "P-3", "only in A", "only in B", "BEV")
      # totals: A = 330 + 30 = 360, B = 390 + 150 = 540
      expect(body).to include("360.00", "540.00", "+180.00", "+50.0%")
      expect(body).to include("js-export-png", "js-export-pdf")
    end

    it "exports the comparison as CSV" do
      get plan_comparison_path(a: plan_a, b: plan_b, from: "2025-01", to: "2025-02", format: :csv)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"])
        .to include("attachment", "compare-sales-plan-2025-vs-optimistic-plan-202501-202502.csv")

      rows = CSV.parse(response.body)
      expect(rows.first).to eq(["Plan comparison", "2025-01 – 2025-02", "plan A", "Sales plan 2025", "plan B", "Optimistic plan"])
      expect(rows[2]).to eq(%w[level code name plan_a plan_b difference difference_pct in_plan_a in_plan_b])
      expect(rows).to include(%w[product P-1 Water 210.0 250.0 40.0 19.0476 1 1],
                              ["product", "P-2", "Protein bar", "20.0", nil, "-20.0", nil, "1", "0"],
                              ["product", "P-3", "Juice", nil, "100.0", "100.0", nil, "0", "1"],
                              %w[group BEV Beverages 210.0 350.0 140.0 66.6667 1 1],
                              %w[total TOTAL All\ products 230.0 350.0 120.0 52.1739 1 1])
      monthly = rows.drop_while { |row| row != ["Monthly totals"] }
      expect(monthly[1..]).to eq([%w[period plan_a plan_b difference], %w[2025-01 110.0 170.0 60.0], %w[2025-02 120.0 180.0 60.0]])
    end

    it "exports the comparison as Excel" do
      get plan_comparison_path(a: plan_a, b: plan_b, format: :xlsx)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq(xlsx)
      expect(response.headers["Content-Disposition"]).to include("compare-sales-plan-2025-vs-optimistic-plan-202501-202503.xlsx")
      Zip::File.open_buffer(StringIO.new(response.body)) do |zip|
        expect(zip.read("xl/workbook.xml")).to include("Comparison", "Monthly totals")
        sheet = zip.read("xl/worksheets/sheet1.xml")
        expect(sheet).to include("P-1", "P-2", "P-3", "TOTAL", "Difference (B - A)")
      end
    end
  end

  describe "authorisation" do
    let(:other_plan) { create(:scenario, name: "Someone else's plan") }

    it "only compares the user's own plans" do
      [plan_comparison_path(a: plan_a, b: other_plan), plan_comparison_path(a: other_plan, b: plan_b),
       plan_comparison_path(a: plan_a, b: other_plan, format: :csv)].each do |path|
        get path

        expect(response).to redirect_to(root_path)
        expect(flash[:alert]).to include("does not exist")
      end
    end

    it "does not list other users' plans in the picker" do
      other_plan

      get plan_comparison_path

      expect(response.body).not_to include("Someone else")
    end

    it "requires a signed-in user" do
      sign_out user

      get plan_comparison_path(a: plan_a, b: plan_b)

      expect(response).to redirect_to(new_user_session_path)
    end
  end
end
