# Seasonal settings of a product or group: Auto / Seasonal / Non-seasonal and
# optionally 12 user-entered monthly indices (normalised to average 1).
class SeasonalitySettingsForm
  class Invalid < StandardError; end

  def initialize(owner, params)
    @owner = owner
    @setting = params[:seasonality_setting].to_s
    @use_indices = params[:use_indices] == "1"
    @raw_indices = Array(params[:indices]).first(12)
  end

  def save!
    raise Invalid, "Unknown seasonality setting" unless SeasonalSettings::SETTINGS.include?(@setting)

    indices = nil
    if @use_indices
      raise Invalid, "User indices need the \"Seasonal\" setting" unless @setting == "seasonal"

      values = @raw_indices.map { |raw| SeriesValidator.parse_number(raw) }
      if values.size != 12 || values.any? { |v| v.nil? || v <= 0 }
        raise Invalid, "Enter 12 positive monthly indices (e.g. 0.85, 1.10)"
      end

      mean = values.sum / 12.0
      indices = values.map { |v| (v / mean).round(5) }
    end

    @owner.update_seasonality!(setting: @setting, indices: indices)
  end
end
