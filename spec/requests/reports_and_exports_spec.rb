require "rails_helper"

RSpec.describe "Reports and exports" do
  let(:xlsx) { "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" }

  let(:user) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: user, name: "Sales plan", horizon: 6) }
  let(:group) { create(:product_group, scenario: scenario, code: "BEV", name: "Beverages") }

  before do
    sign_in user
    create(:product, :seasonal_36, scenario: scenario, code: "P-1", name: "Water", product_group: group)
    create(:product, :too_short, scenario: scenario, code: "P-2", name: "Protein bar")
    run_forecast!(scenario, horizon: 6)
  end

  describe "report" do
    it "lists the user's plans in the reporting module" do
      get reporting_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Sales plan")
    end

    it "renders the KPI report as HTML" do
      get scenario_report_path(scenario, from: "2024-07", to: "2025-03")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/html")
      expect(response.body).to include("P-1", "Beverages")
    end

    it "exports the report as CSV" do
      get scenario_report_path(scenario, format: :csv, from: "2025-01", to: "2025-06")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"]).to include("attachment", "sales-plan-report-202501-202506.csv")
      rows = CSV.parse(response.body)
      expect(rows.first).to eq(["Expected turnover", "2025-01 – 2025-06", "compared with", "2024-01 – 2024-06"])
      expect(rows.map(&:first)).to include("product", "group", "total")
    end

    it "exports the report as Excel" do
      get scenario_report_path(scenario, format: :xlsx)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq(xlsx)
      expect(response.body).to start_with("PK")
    end
  end

  describe "exports" do
    it "exports the plan data as CSV" do
      get scenario_export_plan_path(scenario)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      rows = CSV.parse(response.body, headers: true)
      expect(rows.headers).to eq(%w[product_code product_name group_code period type actual engine_forecast user_value
                                    plan_value trend_break method accuracy_pct])
      water = rows.select { |row| row["product_code"] == "P-1" }
      expect(water.count { |row| row["type"] == "actual" }).to eq(36)
      expect(water.count { |row| row["type"] == "forecast" }).to eq(6)
    end

    it "exports the raw data in the upload format, ready to be uploaded again" do
      get scenario_export_raw_path(scenario)

      expect(response.media_type).to eq("text/csv")
      expect(response.body.lines.first.chomp).to eq("product_code,product_name,period,value,group_code")
      outcome = CsvImport.new(response.body, scenario: create(:scenario, user: user), user: user).call
      expect(outcome).not_to be_fatal
      expect(outcome.rows_ok).to eq(38)
    end

    it "exports the forecast table as Excel" do
      get scenario_export_forecast_path(scenario)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq(xlsx)
      expect(response.headers["Content-Disposition"]).to include("sales-plan-forecast-")
      expect(response.body).to start_with("PK")
    end

    it "does not export another user's plan" do
      other = create(:scenario)

      get scenario_export_raw_path(other)

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to include("does not exist")
    end
  end
end
