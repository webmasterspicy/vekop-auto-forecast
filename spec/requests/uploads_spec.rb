require "rails_helper"

RSpec.describe "CSV uploads" do
  let(:user) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: user) }
  let(:csv) { series_csv({ code: "P-1", name: "Water", values: seasonal_values(8), group: "BEV" }) }

  before { sign_in user }

  def upload(content, filename: "sales.csv", **fields)
    post scenario_uploads_path(scenario), params: { upload: { file: csv_upload(content, filename: filename), **fields } }
  end

  it "shows the upload form" do
    get new_scenario_upload_path(scenario)

    expect(response).to have_http_status(:ok)
  end

  it "validates the file first and loads it into the plan on confirmation" do
    expect { upload(csv) }.to change(scenario.uploads, :count).by(1)

    record = scenario.uploads.first
    expect(response).to redirect_to(scenario_upload_path(scenario, record))
    expect(record).to have_attributes(status: "validated", filename: "sales.csv", separator: ",", mode: "append",
                                      rows_total: 8, rows_ok: 8, rows_failed: 0)
    expect(record.series.first).to include(code: "P-1", category: "short")
    expect(scenario.products).to be_empty

    get scenario_upload_path(scenario, record)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("The file is valid")

    post load_scenario_upload_path(scenario, record)

    expect(response).to redirect_to(scenario_path(scenario))
    expect(flash[:notice]).to start_with("8 values loaded for 1 product(s) (1 new)")
    expect(record.reload).to have_attributes(status: "loaded", parsed_rows: [])
    product = scenario.products.find_by!(code: "P-1")
    expect(product.name).to eq("Water")
    expect(product.product_group.code).to eq("BEV")
    expect(product.series_values).to eq(seasonal_values(8))
  end

  it "loads a semicolon file in replace mode" do
    create(:product, :short_8, scenario: scenario, code: "OLD")
    content = "product_code;product_name;period;value\nP-9;Juice;2024-01;10,5\nP-9;Juice;2024-03;14,5\n"

    upload(content, mode: "replace", separator: "semicolon")
    record = scenario.uploads.first
    expect(record.separator).to eq(";")
    post load_scenario_upload_path(scenario, record)

    expect(scenario.products.pluck(:code)).to eq(%w[P-9])
    expect(scenario.products.first.series_values).to eq([10.5, 12.5, 14.5])
    expect(flash[:notice]).to include("1 missing month(s) filled by interpolation")
  end

  it "keeps the valid rows of a file with row errors" do
    upload("#{csv}P-1,Water,2025-13,1,BEV\n")

    record = scenario.uploads.first
    expect(record).to have_attributes(status: "validated", rows_ok: 8, rows_failed: 1)
    expect(record.errors_only.first).to include(row: 10, column: "period")
  end

  it "rejects a file without the required columns" do
    upload("code;name\nP-1;Water\n")

    record = scenario.uploads.first
    expect(record).to be_rejected
    expect(record).not_to be_loadable
    get scenario_upload_path(scenario, record)
    expect(response.body).to include("Missing column(s)")
  end

  it "asks for a file when none is chosen" do
    post scenario_uploads_path(scenario), params: { upload: { mode: "append" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(scenario.uploads).to be_empty
  end

  context "as a demo user" do
    let(:user) { create(:user, :demo) }

    it "rejects a file with two products and does not load it" do
      upload(series_csv({ code: "P-1", values: [1, 2, 3] }, { code: "P-2", values: [4, 5, 6] }))

      record = scenario.uploads.first
      expect(record).to have_attributes(status: "rejected", rows_ok: 0)
      expect(record.errors_only.first[:message]).to include("The demo version allows 1 product series per plan")

      post load_scenario_upload_path(scenario, record)

      expect(response).to redirect_to(scenario_upload_path(scenario, record))
      expect(flash[:alert]).to eq("This upload cannot be loaded.")
      expect(scenario.products).to be_empty
    end

    it "accepts a single product" do
      upload(series_csv({ code: "P-1", values: [1, 2, 3] }))

      expect(scenario.uploads.first).to be_loadable
    end
  end
end
