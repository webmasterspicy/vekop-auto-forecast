module ForecastEngine
  # manual corrections and trend breaks on a forecast. positions are 0-based into the horizon.
  module Adjustment
    module_function

    def apply(base:, start_month:, overrides: {}, breaks: [], seasonal_indices: nil)
      base = normalise_base(base)
      start_month = Validation.start_month!(start_month)
      indices = Validation.seasonal_indices!(seasonal_indices) || Array.new(12, 1.0)
      overrides = normalise_overrides(overrides, base.size)
      breaks = normalise_breaks(breaks, base.size)
      index_at = ->(i) { indices[Stats.month_index(start_month, i)] }

      values = Array.new(base.size) { |i| overrides.fetch(i, base[i]) }
      segments = breaks.each_with_index.map do |from, k|
        if k + 1 < breaks.size
          to = breaks[k + 1] - 1
        else
          to = base.size - 1
        end
        segment(from, to, base, overrides, index_at, values)
      end
      { values: values, segments: segments }
    end

    def segment(from, to, base, overrides, index_at, values)
      range = (from..to)
      anchors = overrides.keys.select { |i| range.cover?(i) }.sort
      base_line = base_line(range, base, index_at)

      intercept, slope, basis =
        case anchors.size
        when 0
          base_line ? [*base_line, "base"] : [nil, nil, "base"]
        when 1
          i = anchors.first
          slope = base_line ? base_line[1] : 0.0
          [(overrides[i] / index_at.call(i)) - (slope * i), slope, "anchor_with_base_slope"]
        else
          ys = anchors.map { |i| overrides[i] / index_at.call(i) }
          [*Stats.linear_regression(anchors, ys), "anchors"]
        end

      if anchors.any?
        range.each do |i|
          values[i] = overrides.key?(i) ? overrides[i] : (intercept + (slope * i)) * index_at.call(i)
        end
      end

      { "from" => from, "to" => to, "intercept" => intercept, "slope" => slope, "anchors" => anchors,
        "basis" => basis }
    end

    # OLS line through the deseasonalised base of the segment -> [intercept, slope], a flat line, or nil
    def base_line(range, base, index_at)
      points = range.reject { |i| base[i].nil? }
      return nil if points.empty?

      ys = points.map { |i| base[i] / index_at.call(i) }
      return [ys.first, 0.0] if points.size == 1

      Stats.linear_regression(points, ys)
    end

    def normalise_base(base)
      raise ArgumentError, "base must be an Array" unless base.is_a?(Array)

      base.each_with_index.map { |v, i| v.nil? ? nil : Validation.number!(v, "base[#{i}]") }
    end

    def normalise_overrides(overrides, size)
      raise ArgumentError, "overrides must be a Hash of index => value" unless overrides.is_a?(Hash)

      overrides.each_with_object({}) do |(key, value), result|
        next if value.nil?

        index = position!(key, size, "overrides key")
        result[index] = Validation.number!(value, "overrides[#{key.inspect}]")
      end
    end

    def normalise_breaks(breaks, size)
      raise ArgumentError, "breaks must be an Array of indexes" unless breaks.is_a?(Array)

      breaks.map { |b| position!(b, size, "break") }.uniq.sort
    end

    # integer, or a string of digits (JSON object keys arrive as strings)
    def position!(key, size, name)
      index = if key.is_a?(Integer) then key
              elsif key.is_a?(String) && key.match?(/\A\d+\z/) then key.to_i
              else raise ArgumentError, "#{name} #{key.inspect} is not an index"
              end
      raise ArgumentError, "#{name} #{index} is outside the horizon 0..#{size - 1}" unless index.between?(0, size - 1)

      index
    end
  end
end
