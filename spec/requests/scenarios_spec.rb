require "rails_helper"

RSpec.describe "Plans (scenarios)" do
  let(:user) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: user, name: "Sales plan") }

  before { sign_in user }

  describe "CRUD" do
    it "lists the user's own plans only" do
      scenario
      create(:scenario, user: user, name: "Old plan").archive!
      create(:scenario, name: "Foreign plan")

      get scenarios_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Sales plan", "Old plan")
      expect(response.body).not_to include("Foreign plan")
    end

    it "shows the new plan form with the default horizon" do
      get new_scenario_path

      expect(response).to have_http_status(:ok)
    end

    it "creates a plan and continues to the upload" do
      expect { post scenarios_path, params: { scenario: { name: "Plan 2027", horizon: 12 } } }
        .to change(user.scenarios, :count).by(1)

      plan = user.scenarios.last
      expect(plan.name).to eq("Plan 2027")
      expect(response).to redirect_to(new_scenario_upload_path(plan))
    end

    it "does not create an invalid plan" do
      expect { post scenarios_path, params: { scenario: { name: "", horizon: 30 } } }
        .not_to change(Scenario, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "shows a plan without and with a forecast" do
      product = create(:product, :seasonal_36, scenario: scenario)
      get scenario_path(scenario)
      expect(response).to have_http_status(:ok)

      run_forecast!(scenario)
      get scenario_path(scenario)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(product.code)
    end

    it "updates a plan" do
      get edit_scenario_path(scenario)
      expect(response).to have_http_status(:ok)

      patch scenario_path(scenario), params: { scenario: { name: "Renamed", horizon: 6 } }

      expect(response).to redirect_to(scenario_path(scenario))
      expect(scenario.reload).to have_attributes(name: "Renamed", horizon: 6)
    end

    it "deletes a plan with its data" do
      create(:product, :short_8, scenario: scenario)

      delete scenario_path(scenario)

      expect(response).to redirect_to(scenarios_path)
      expect(Scenario.exists?(scenario.id)).to be(false)
      expect(Product.where(scenario_id: scenario.id)).to be_empty
    end

    it "archives a plan" do
      post archive_scenario_path(scenario)

      expect(response).to redirect_to(scenario_path(scenario))
      expect(scenario.reload).to be_archived
    end
  end

  describe "ownership" do
    let(:other_plan) { create(:scenario, name: "Not mine") }

    it "treats another user's plan as not found" do
      get scenario_path(other_plan)

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq("The page you were looking for does not exist.")
    end

    it "does not change or delete another user's plan" do
      patch scenario_path(other_plan), params: { scenario: { name: "Hijacked" } }
      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to include("does not exist")

      delete scenario_path(other_plan)
      expect(response).to redirect_to(root_path)

      expect(other_plan.reload.name).to eq("Not mine")
    end

    it "hides another user's plan from the nested pages" do
      product = create(:product, :short_8, scenario: other_plan)

      get scenario_product_path(other_plan, product)
      expect(response).to redirect_to(root_path)

      get scenario_report_path(other_plan)
      expect(response).to redirect_to(root_path)
    end
  end

  describe "archived plan" do
    let(:archived) { create(:scenario, :archived, user: user, name: "Closed plan") }

    it "can be opened" do
      get scenario_path(archived)

      expect(response).to have_http_status(:ok)
    end

    it "is read-only" do
      create(:product, :short_8, scenario: archived)
      read_only = "Archived plans are read-only. Copy the plan to continue working on it."

      patch scenario_path(archived), params: { scenario: { name: "Changed" } }
      expect(flash[:alert]).to eq(read_only)
      expect(archived.reload.name).to eq("Closed plan")

      get new_scenario_upload_path(archived)
      expect(flash[:alert]).to eq(read_only)

      expect { post scenario_forecast_runs_path(archived), params: { horizon: 6 } }
        .not_to have_enqueued_job(ForecastRunJob)
      expect(flash[:alert]).to eq(read_only)

      post archive_scenario_path(archived)
      expect(flash[:alert]).to eq(read_only)
    end

    it "can be copied into a new active plan" do
      create(:product, :short_8, scenario: archived, code: "P-1")

      get copy_scenario_path(archived)
      expect(response).to have_http_status(:ok)

      expect { post copy_scenario_path(archived), params: { name: "Reopened", with_data: "1", with_hierarchy: "1" } }
        .to change(user.scenarios, :count).by(1)

      copy = user.scenarios.find_by!(name: "Reopened")
      expect(copy).to be_active
      expect(copy.products.pluck(:code)).to eq(%w[P-1])
      expect(response).to redirect_to(scenario_path(copy))
    end
  end

  it "copies an active plan without data and archives the source" do
    create(:product, :short_8, scenario: scenario)

    post copy_scenario_path(scenario), params: { name: "Next year", with_data: "0", archive_source: "1" }

    copy = user.scenarios.find_by!(name: "Next year")
    expect(copy.products).to be_empty
    expect(scenario.reload).to be_archived
    expect(response).to redirect_to(new_scenario_upload_path(copy))
  end
end
