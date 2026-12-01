# frozen_string_literal: true

module ForecastEngine
  # The outcome of ForecastEngine.forecast for one series. Read-only;
  # #to_h gives a JSON-friendly Hash (String keys, Symbols as Strings).
  class Result
    ATTRIBUTES = %i[
      status length_category n horizon
      method method_label params method_source method_note
      accuracy accuracy_metric traffic_light
      seasonal seasonality_source seasonality_test seasonal_indices seasonal_indices_source
      holdout candidates forecast
    ].freeze

    attr_reader(*ATTRIBUTES)

    def initialize(**attributes)
      unknown = attributes.keys - ATTRIBUTES
      raise ArgumentError, "unknown result attributes: #{unknown.join(', ')}" if unknown.any?

      ATTRIBUTES.each { |name| instance_variable_set(:"@#{name}", attributes[name]) }
      freeze
    end

    def ok?
      status == :ok
    end

    def manual_required?
      status == :manual_required
    end

    def selected_candidate
      candidates.find { |c| c["selected"] }
    end

    def to_h
      ATTRIBUTES.to_h { |name| [name.to_s, json_value(public_send(name))] }
    end

    private

    def json_value(value)
      case value
      when Symbol then value.to_s
      when Hash then value.to_h { |k, v| [k.to_s, json_value(v)] }
      when Array then value.map { |v| json_value(v) }
      else value
      end
    end
  end
end
