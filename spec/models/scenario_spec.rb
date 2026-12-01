require "rails_helper"

RSpec.describe Scenario do
  describe "validations" do
    it "is valid from the factory" do
      expect(build(:scenario)).to be_valid
    end

    it "requires a name and a positive horizon" do
      scenario = build(:scenario, name: "", horizon: 0)

      expect(scenario).not_to be_valid
      expect(scenario.errors.attribute_names).to include(:name, :horizon)
    end

    it "only accepts known statuses" do
      expect(build(:scenario, status: "deleted")).not_to be_valid
    end
  end

  describe "horizon limit" do
    it "allows up to the max_horizon setting (24 months by default)" do
      expect(build(:scenario, horizon: 24)).to be_valid

      scenario = build(:scenario, horizon: 25)
      expect(scenario).not_to be_valid
      expect(scenario.errors[:horizon]).to include("must be at most 24 months")
    end

    it "follows a lower limit set by the admin" do
      AppSetting.set(:max_horizon, 6)

      expect(build(:scenario, horizon: 6)).to be_valid
      scenario = build(:scenario, horizon: 7)
      expect(scenario).not_to be_valid
      expect(scenario.errors[:horizon]).to include("must be at most 6 months")
    end
  end

  describe "#archive!" do
    it "makes the plan read-only and records when it was archived" do
      scenario = create(:scenario)
      expect(scenario).to be_active
      expect(scenario).not_to be_read_only

      scenario.archive!

      scenario.reload
      expect(scenario.status).to eq("archived")
      expect(scenario).to be_archived
      expect(scenario).to be_read_only
      expect(scenario.archived_at).to be_within(5.seconds).of(Time.current)
    end

    it "moves the plan from the active to the archived scope" do
      scenario = create(:scenario)
      scenario.archive!

      expect(described_class.active).not_to include(scenario)
      expect(described_class.archived).to include(scenario)
    end
  end

  describe "runs" do
    let(:scenario) { create(:scenario) }

    it "returns the latest finished run, ignoring queued and failed ones" do
      older = create(:forecast_run, :finished, scenario: scenario, finished_at: 2.days.ago)
      newer = create(:forecast_run, :finished, scenario: scenario, finished_at: 1.hour.ago)
      create(:forecast_run, scenario: scenario, status: "failed", finished_at: Time.current)
      queued = create(:forecast_run, scenario: scenario)

      expect(scenario.latest_run).to eq(newer)
      expect(scenario.latest_run).not_to eq(older)
      expect(scenario.pending_run).to eq(queued)
    end

    it "has no current results before the first finished run" do
      expect(scenario.latest_run).to be_nil
      expect(scenario.current_results).to be_empty
    end
  end

  it "knows the first and last month of its actuals" do
    scenario = create(:scenario)
    create(:product, scenario: scenario, values: [1, 2, 3], start: Date.new(2024, 2, 1))
    create(:product, scenario: scenario, values: [1], start: Date.new(2023, 12, 1))

    expect(scenario.first_actual_period).to eq(Date.new(2023, 12, 1))
    expect(scenario.last_actual_period).to eq(Date.new(2024, 4, 1))
  end
end
