require "rails_helper"

RSpec.describe ProductGroup do
  let(:scenario) { create(:scenario) }
  let(:food) { create(:product_group, scenario: scenario, code: "FOOD") }

  describe "one level of nesting" do
    it "allows a top-level group as parent" do
      dairy = build(:product_group, scenario: scenario, code: "DAIRY", parent: food)

      expect(dairy).to be_valid
    end

    it "rejects a parent that is itself a sub-group" do
      dairy = create(:product_group, scenario: scenario, code: "DAIRY", parent: food)
      cheese = build(:product_group, scenario: scenario, code: "CHEESE", parent: dairy)

      expect(cheese).not_to be_valid
      expect(cheese.errors[:parent]).to include("must be a top-level group (one level of nesting)")
    end

    it "rejects a parent on a group that already has sub-groups" do
      create(:product_group, scenario: scenario, code: "DAIRY", parent: food)
      all = create(:product_group, scenario: scenario, code: "ALL")

      food.parent = all

      expect(food).not_to be_valid
      expect(food.errors[:parent]).to include("cannot be set on a group that has sub-groups")
    end

    it "rejects the group itself as parent" do
      food.parent = food

      expect(food).not_to be_valid
      expect(food.errors[:parent]).to include("cannot be the group itself")
    end

    it "rejects a parent from another plan" do
      other = create(:product_group, code: "OTHER")
      group = build(:product_group, scenario: scenario, parent: other)

      expect(group).not_to be_valid
      expect(group.errors[:parent]).to include("must belong to the same plan")
    end
  end

  describe "codes" do
    it "strips the code and keeps it unique within a plan" do
      group = create(:product_group, scenario: scenario, code: "  BEV ")
      expect(group.code).to eq("BEV")

      expect(build(:product_group, scenario: scenario, code: "BEV")).not_to be_valid
      expect(build(:product_group, code: "BEV")).to be_valid
    end
  end

  describe "#all_products" do
    it "includes the products of its sub-groups" do
      dairy = create(:product_group, scenario: scenario, code: "DAIRY", parent: food)
      bread = create(:product, scenario: scenario, code: "B-1", product_group: food)
      milk = create(:product, scenario: scenario, code: "M-1", product_group: dairy)
      create(:product, scenario: scenario, code: "X-1")

      expect(food.all_products).to eq([bread, milk])
      expect(dairy.all_products).to eq([milk])
    end
  end

  describe "seasonal settings" do
    it "falls back to the parent group's setting and indices" do
      indices = Array.new(12) { |i| i < 6 ? 0.8 : 1.2 }
      food.update_seasonality!(setting: "seasonal", indices: indices)
      dairy = create(:product_group, scenario: scenario, code: "DAIRY", parent: food)

      expect(dairy.effective_seasonality).to eq("seasonal")
      expect(dairy.effective_user_indices).to eq(indices)

      dairy.update!(seasonality_setting: "non_seasonal")
      expect(dairy.effective_seasonality).to eq("non_seasonal")
    end
  end
end
