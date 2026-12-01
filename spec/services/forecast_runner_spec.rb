require "rails_helper"

RSpec.describe ForecastRunner do
  let(:full_user) { create(:user, :full) }
  let(:demo_user) { create(:user, :demo) }
  let(:scenario) { create(:scenario, user: full_user, horizon: 6) }

  describe "a finished run" do
    let!(:product) { create(:product, :seasonal_36, scenario: scenario) }
    let(:run) { run_forecast!(scenario, horizon: 6) }
    let(:result) { run.forecast_results.find_by!(product: product) }

    it "finishes the run and records its progress" do
      expect(run).to be_finished
      expect(run.started_at).to be_present
      expect(run.finished_at).to be >= run.started_at
      expect(run.products_total).to eq(1)
      expect(run.products_done).to eq(1)
      expect(run.progress_percent).to eq(100)
      expect(run.error_message).to be_nil
    end

    it "stores the chosen method, its accuracy and every candidate's score" do
      expect(result).to be_ok
      expect(result.method).to eq("decomposition")
      expect(result.method_label).to be_present
      expect(result.accuracy).to be_between(0, 10)
      expect(result.accuracy_metric).to be_present
      expect(result.traffic_light).to eq(:green)
      expect(result.length_category).to eq("long")
      expect(result.observations_count).to eq(36)
      expect(result.seasonal).to be(true)
      expect(result.seasonality_source).to eq("auto_detected")
      expect(result.candidates.map { |c| c[:method] }).to include("ses", "holt", "decomposition")
      expect(result.candidates.count { |c| c[:selected] }).to eq(1)
    end

    it "writes one forecast value per month of the horizon, starting after the last actual" do
      values = result.forecast_values

      expect(values.map(&:period)).to eq((0...6).map { |k| Date.new(2025, 1, 1) >> k })
      expect(values.map(&:engine_value)).to all(be > 0)
      expect(values.map(&:user_value)).to all(be_nil)
      expect(values.map(&:is_break)).to all(be(false))
    end

    it "stores the computed seasonal indices on the product" do
      run

      expect(product.reload.computed_indices.size).to eq(12)
      expect(product.computed_indices.sum / 12).to be_within(0.01).of(1.0)
    end
  end

  it "forecasts a short series with exponential smoothing methods" do
    product = create(:product, :short_8, scenario: scenario)

    result = run_forecast!(scenario).forecast_results.find_by!(product: product)

    expect(result).to be_ok
    expect(result.length_category).to eq("short")
    expect(%w[ses holt]).to include(result.method)
    expect(result.forecast_values.first.period).to eq(Date.new(2025, 1, 1))
  end

  it "asks for manual planning when the series has only 2 months" do
    product = create(:product, :too_short, scenario: scenario)

    run = run_forecast!(scenario, horizon: 4)
    result = run.forecast_results.find_by!(product: product)

    expect(run).to be_finished
    expect(result).to be_manual_required
    expect(result.method).to be_nil
    expect(result.accuracy).to be_nil
    expect(result.length_category).to eq("too_short")
    expect(result.forecast_values.size).to eq(4)
    expect(result.forecast_values.map(&:engine_value)).to all(be_nil)
  end

  it "only forecasts the selected products" do
    create(:product, :short_8, scenario: scenario, code: "A")
    selected = create(:product, :short_8, scenario: scenario, code: "B")

    run = run_forecast!(scenario, product_ids: [selected.id])

    expect(run.forecast_results.map(&:product)).to eq([selected])
    expect(run.products_total).to eq(1)
  end

  describe "seasonal settings" do
    let(:indices) { SeriesSpecHelpers::PROFILE.dup }

    before do
      product = create(:product, :seasonal_36, scenario: scenario)
      product.update_seasonality!(setting: "seasonal", indices: indices)
    end

    it "passes a full user's setting and indices to the engine" do
      expect(ForecastEngine).to receive(:forecast)
        .with(kind_of(Array), hash_including(seasonality: :seasonal, seasonal_indices: indices))
        .and_call_original

      result = run_forecast!(scenario).forecast_results.first

      expect(result.seasonality_source).to eq("user")
    end

    it "ignores them for a demo user (fully automatic forecast)" do
      scenario.update!(user: demo_user)

      expect(ForecastEngine).to receive(:forecast)
        .with(kind_of(Array), hash_including(seasonality: :auto, seasonal_indices: nil))
        .and_call_original

      result = run_forecast!(scenario, user: demo_user).forecast_results.first

      expect(result.seasonality_source).to eq("auto_detected")
    end

    it "uses the group's setting when the product is on auto" do
      group = create(:product_group, scenario: scenario, seasonality_setting: "non_seasonal")
      product = scenario.products.first
      product.update!(product_group: group)
      product.update_seasonality!(setting: "auto", indices: nil)

      result = run_forecast!(scenario).forecast_results.first

      expect(result.seasonal).to be(false)
      expect(result.seasonality_source).to eq("user")
    end
  end

  describe "manual corrections" do
    def correct_and_rerun(user)
      first = run_forecast!(scenario, user: user)
      values = first.forecast_results.first.forecast_values.to_a
      values[1].update!(user_value: 999)
      values[3].update!(is_break: true)
      # one more month of actuals: the next run's horizon starts a month later
      scenario.products.first.observations.create!(period: Date.new(2025, 1, 1), value: 150)

      second = run_forecast!(scenario, user: user)
      [values, second.forecast_results.first.forecast_values.index_by(&:period)]
    end

    it "carries a full user's overrides and trend breaks over to the next run by period" do
      create(:product, :seasonal_36, scenario: scenario)

      old, new = correct_and_rerun(full_user)

      expect(new.keys.first).to eq(Date.new(2025, 2, 1))
      expect(new[old[1].period].user_value).to eq(999)
      expect(new[old[3].period].is_break).to be(true)
      expect(new.values.count { |v| v.user_value.present? }).to eq(1)
      expect(new.values.count(&:is_break)).to eq(1)
    end

    it "does not carry corrections over for a demo user" do
      scenario.update!(user: demo_user)
      create(:product, :seasonal_36, scenario: scenario)

      _old, new = correct_and_rerun(demo_user)

      expect(new.values.map(&:user_value)).to all(be_nil)
      expect(new.values.map(&:is_break)).to all(be(false))
    end
  end

  it "marks the run as failed when the engine raises" do
    create(:product, :short_8, scenario: scenario)
    allow(ForecastEngine).to receive(:forecast).and_raise(RuntimeError, "engine exploded")

    run = run_forecast!(scenario)

    expect(run).to be_failed
    expect(run.error_message).to eq("RuntimeError: engine exploded")
    expect(run.finished_at).to be_present
    expect(run.forecast_results).to be_empty
    expect(scenario.latest_run).to be_nil
  end
end
