# frozen_string_literal: true

module ForecastEngine
  # Argument checks shared by ForecastEngine.forecast and Adjustment.apply.
  # Every check raises ArgumentError with a message that can be shown to a
  # developer; user-facing validation belongs to the upload/UI layer.
  module Validation
    SEASONALITY_SETTINGS = %i[auto seasonal non_seasonal].freeze
    MAX_HORIZON = 24

    module_function

    def values!(values)
      raise ArgumentError, "values must be an Array" unless values.is_a?(Array)

      values.each_with_index.map do |v, i|
        number!(v, "values[#{i}]")
      end
    end

    def start_month!(start_month)
      unless start_month.is_a?(Integer) && start_month.between?(1, 12)
        raise ArgumentError, "start_month must be an Integer between 1 and 12 (got #{start_month.inspect})"
      end

      start_month
    end

    def horizon!(horizon)
      unless horizon.is_a?(Integer) && horizon.between?(1, MAX_HORIZON)
        raise ArgumentError, "horizon must be an Integer between 1 and #{MAX_HORIZON} (got #{horizon.inspect})"
      end

      horizon
    end

    def seasonality!(setting)
      symbol = setting.respond_to?(:to_sym) ? setting.to_sym : nil
      unless SEASONALITY_SETTINGS.include?(symbol)
        raise ArgumentError,
              "seasonality must be one of #{SEASONALITY_SETTINGS.map(&:inspect).join(', ')} (got #{setting.inspect})"
      end

      symbol
    end

    # nil / "auto" (automatic selection) or one of the method keys.
    def method!(method, keys)
      return nil if method.nil? || method.to_s.empty? || method.to_s == "auto"
      return method.to_s if keys.include?(method.to_s)

      raise ArgumentError, "method must be nil, \"auto\" or one of #{keys.join(', ')} (got #{method.inspect})"
    end

    # nil, or 12 positive finite numbers with index 0 = January.
    def seasonal_indices!(indices)
      return nil if indices.nil?

      unless indices.is_a?(Array) && indices.size == 12
        raise ArgumentError, "seasonal_indices must be an Array of 12 numbers (January first)"
      end

      indices.each_with_index.map do |v, i|
        f = number!(v, "seasonal_indices[#{i}]")
        raise ArgumentError, "seasonal_indices[#{i}] must be positive (got #{v.inspect})" unless f.positive?

        f
      end
    end

    def number!(value, name)
      raise ArgumentError, "#{name} must be a number (got #{value.inspect})" unless value.is_a?(Numeric)

      f = value.to_f
      raise ArgumentError, "#{name} must be finite (got #{value.inspect})" unless f.finite?

      f
    end
  end
end
