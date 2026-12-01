module Admin
  # Master data: period settings and default parameters.
  class SettingsController < BaseController
    def show
      @values = AppSetting::DEFINITIONS.keys.index_with { |key| AppSetting.get(key) }
      @errors = {}
    end

    def update
      submitted = params.fetch(:settings, {}).permit(*AppSetting::DEFINITIONS.keys)
      @errors = {}
      AppSetting.transaction do
        submitted.each do |key, value|
          setting = AppSetting.set(key, value)
          @errors[key] = setting.errors.full_messages.to_sentence if setting.errors.any?
        end
        raise ActiveRecord::Rollback if @errors.any?
      end
      AppSetting.reset_cache

      if @errors.empty?
        redirect_to admin_settings_path, notice: "Settings have been saved."
      else
        @values = AppSetting::DEFINITIONS.keys.index_with { |key| submitted[key] || AppSetting.get(key) }
        render :show, status: :unprocessable_content
      end
    end
  end
end
