# Editing a product's monthly actuals by hand (in addition to CSV uploads and
# the API): change or remove months and add new ones. Gaps inside the series
# are filled by linear interpolation, as with uploads.
class ObservationsController < ApplicationController
  before_action -> { load_scenario }
  before_action :load_product
  before_action -> { authorize @scenario, :upload? }, except: :index

  def index
    authorize @scenario, :show?
    @observations = @product.observations.to_a
    @next_period = (@observations.last&.period || Date.current.beginning_of_month.prev_month).next_month
  end

  # Add one month (or overwrite it if it exists).
  def create
    period = SeriesValidator.parse_period(params[:period])
    value = SeriesValidator.parse_number(params[:value])
    if period.nil? || value.nil?
      return redirect_to scenario_product_observations_path(@scenario, @product),
                         alert: "Enter the month as YYYY-MM and a numeric value."
    end

    save_months({ period => value })
    redirect_to scenario_product_observations_path(@scenario, @product),
                notice: "#{period.strftime('%Y-%m')} saved. Run the forecast again to update the plan."
  end

  # The whole table at once: changed values are saved, emptied months removed.
  def update_all
    submitted = params.fetch(:values, {}).permit!.to_h
    changes = {}
    errors = []
    submitted.each do |raw_period, raw_value|
      period = SeriesValidator.parse_period(raw_period)
      next unless period

      if raw_value.to_s.strip.empty?
        changes[period] = nil
      elsif (value = SeriesValidator.parse_number(raw_value))
        changes[period] = value
      else
        errors << "#{raw_period}: \"#{raw_value}\" is not a number"
      end
    end
    return redirect_to(scenario_product_observations_path(@scenario, @product), alert: errors.to_sentence) if errors.any?

    save_months(changes)
    redirect_to scenario_product_observations_path(@scenario, @product),
                notice: "Actuals saved. Run the forecast again to update the plan."
  end

  private

  def load_product
    @product = @scenario.products.find(params[:product_id])
  end

  def save_months(changes)
    existing = @product.observations.index_by(&:period)
    Observation.transaction do
      changes.each do |period, value|
        current = existing[period]
        if value.nil?
          current&.destroy!
        elsif current.nil? || current.interpolated || current.value.to_f != value
          Observation.upsert({ product_id: @product.id, period: period, value: value, interpolated: false },
                             unique_by: %i[product_id period], record_timestamps: false)
        end
      end
      SeriesIngest.refill_gaps(@product)
      @scenario.touch
    end
  end
end
