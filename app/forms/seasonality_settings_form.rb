# Forecast settings of a product or group (full tier):
#   seasonality_setting  Auto / Seasonal / Non-seasonal
#   use_indices/indices  12 user-entered monthly indices (normalised to average 1)
#   method_setting       Auto or a fixed method (optional field)
#   history_start        YYYY-MM; actuals before it are ignored (optional field, blank clears)
class SeasonalitySettingsForm
  class Invalid < StandardError; end

  def initialize(owner, params)
    @owner = owner
    @setting = params[:seasonality_setting].to_s
    @use_indices = params[:use_indices] == "1"
    @raw_indices = Array(params[:indices]).first(12)
    @method = params.key?(:method_setting) ? params[:method_setting].to_s : nil
    @history_given = params.key?(:history_start)
    @raw_history = params[:history_start].to_s.strip
  end

  def save!
    raise Invalid, "Unknown seasonality setting" unless SeasonalSettings::SETTINGS.include?(@setting)
    if @method && !SeasonalSettings.method_settings.include?(@method)
      raise Invalid, "Unknown forecast method"
    end

    indices = parse_indices
    history = parse_history

    @owner.transaction do
      attrs = { seasonality_setting: @setting }
      attrs[:method_setting] = @method if @method
      attrs[:history_start] = history if @history_given
      @owner.update!(attrs)
      @owner.replace_user_indices!(indices)
    end
  end

  private

  def parse_indices
    return nil unless @use_indices
    raise Invalid, "User indices need the \"Seasonal\" setting" unless @setting == "seasonal"

    values = @raw_indices.map { |raw| SeriesValidator.parse_number(raw) }
    if values.size != 12 || values.any? { |v| v.nil? || v <= 0 }
      raise Invalid, "Enter 12 positive monthly indices (e.g. 0.85, 1.10)"
    end

    mean = values.sum / 12.0
    values.map { |v| (v / mean).round(5) }
  end

  def parse_history
    return nil if @raw_history.empty?

    SeriesValidator.parse_period(@raw_history) ||
      raise(Invalid, "\"Use history from\" must be a month like 2023-01")
  end
end
