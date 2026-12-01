# frozen_string_literal: true

require "forecast_engine"

RSpec.describe ForecastEngine::Accuracy do
  describe ".mape" do
    it "matches a hand-calculated value" do
      # |100-110|/100 = 0.10, |200-180|/200 = 0.10 -> 10 %
      expect(described_class.mape([100, 200], [110, 180])).to be_within(1e-12).of(10.0)
    end

    it "uses the absolute actual value for negative actuals" do
      expect(described_class.mape([-100], [-90])).to be_within(1e-12).of(10.0)
    end

    it "is undefined for a zero actual" do
      expect { described_class.mape([0, 1], [1, 1]) }.to raise_error(ArgumentError)
    end

    it "requires equal lengths" do
      expect { described_class.mape([1, 2], [1]) }.to raise_error(ArgumentError)
    end
  end

  describe ".smape" do
    it "matches a hand-calculated value" do
      # 2*20/(100+80) = 0.2222..., zero/zero counts as 0 -> mean 0.1111... -> 11.11 %
      expect(described_class.smape([100, 0], [80, 0])).to be_within(1e-9).of(100.0 / 9)
    end

    it "is 200 % when the actual is zero and the forecast is not" do
      expect(described_class.smape([0], [5])).to eq(200.0)
    end
  end

  describe ".metric_for" do
    it "uses MAPE unless the series contains a zero" do
      expect(described_class.metric_for([1.0, 2.0, -3.0])).to eq("MAPE")
      expect(described_class.metric_for([1.0, 0.0, 2.0])).to eq("sMAPE")
    end
  end

  describe ".score" do
    it "dispatches on the metric name" do
      expect(described_class.score("MAPE", [100], [90])).to be_within(1e-12).of(10.0)
      expect(described_class.score("sMAPE", [100], [90])).to be_within(1e-12).of(2000.0 / 190)
      expect { described_class.score("RMSE", [1], [1]) }.to raise_error(ArgumentError)
    end
  end

  describe ".traffic_light" do
    it "is green below 10, amber from 10 to 25 and red above 25" do
      expect(described_class.traffic_light(0.0)).to eq(:green)
      expect(described_class.traffic_light(9.999)).to eq(:green)
      expect(described_class.traffic_light(10.0)).to eq(:amber)
      expect(described_class.traffic_light(25.0)).to eq(:amber)
      expect(described_class.traffic_light(25.001)).to eq(:red)
      expect(described_class.traffic_light(nil)).to be_nil
    end

    it "is available as ForecastEngine.traffic_light" do
      expect(ForecastEngine.traffic_light(12.5)).to eq(:amber)
      expect(ForecastEngine.traffic_light(3)).to eq(:green)
    end
  end
end
