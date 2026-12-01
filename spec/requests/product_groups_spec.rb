require "rails_helper"

RSpec.describe "Product groups" do
  let(:user) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: user) }
  let!(:food) { create(:product_group, scenario: scenario, code: "FOOD", name: "Food") }

  before { sign_in user }

  it "lists, shows and creates groups" do
    get scenario_product_groups_path(scenario)
    expect(response).to have_http_status(:ok)

    get scenario_product_group_path(scenario, food)
    expect(response).to have_http_status(:ok)

    get new_scenario_product_group_path(scenario)
    expect(response).to have_http_status(:ok)

    post scenario_product_groups_path(scenario),
         params: { product_group: { code: "DAIRY", name: "Dairy", parent_id: food.id } }

    expect(response).to redirect_to(scenario_product_groups_path(scenario))
    expect(scenario.product_groups.find_by!(code: "DAIRY").parent).to eq(food)
  end

  it "refuses a second level of nesting" do
    dairy = create(:product_group, scenario: scenario, code: "DAIRY", parent: food)

    post scenario_product_groups_path(scenario),
         params: { product_group: { code: "CHEESE", name: "Cheese", parent_id: dairy.id } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(scenario.product_groups.exists?(code: "CHEESE")).to be(false)
  end

  it "assigns products to groups" do
    product = create(:product, :short_8, scenario: scenario)

    patch assign_scenario_product_groups_path(scenario), params: { assignments: { product.id => food.id } }

    expect(product.reload.product_group).to eq(food)
  end

  it "saves a group's seasonal indices normalised to a mean of 1" do
    patch seasonality_scenario_product_group_path(scenario, food),
          params: { seasonality_setting: "seasonal", use_indices: "1", indices: Array.new(6, "2") + Array.new(6, "4") }

    expect(food.reload.own_user_indices).to eq(Array.new(6, 0.66667) + Array.new(6, 1.33333))
  end

  it "deletes a group and keeps its products ungrouped" do
    product = create(:product, :short_8, scenario: scenario, product_group: food)

    delete scenario_product_group_path(scenario, food)

    expect(ProductGroup.exists?(food.id)).to be(false)
    expect(product.reload.product_group).to be_nil
  end

  context "as a demo user" do
    let(:user) { create(:user, :demo) }

    it "cannot manage the hierarchy" do
      post scenario_product_groups_path(scenario), params: { product_group: { code: "X", name: "X" } }

      expect(flash[:alert]).to start_with("This feature is part of the full version")
      expect(scenario.product_groups.exists?(code: "X")).to be(false)
    end
  end
end
