# CSV upload: validate first (row-level report), load on confirmation.
class UploadsController < ApplicationController
  MAX_FILE_SIZE = 20.megabytes

  before_action -> { load_scenario }
  before_action -> { authorize @scenario, :upload? }, only: %i[new create load]

  def new
    @upload = @scenario.uploads.new(mode: @scenario.products.any? ? "append" : "replace")
  end

  def create
    file = params.dig(:upload, :file)
    if file.blank?
      @upload = @scenario.uploads.new(mode: params.dig(:upload, :mode) || "append")
      flash.now[:alert] = "Choose a CSV file to upload."
      return render :new, status: :unprocessable_content
    end
    if file.size > MAX_FILE_SIZE
      @upload = @scenario.uploads.new(mode: params.dig(:upload, :mode) || "append")
      flash.now[:alert] = "The file is larger than #{MAX_FILE_SIZE / 1.megabyte} MB."
      return render :new, status: :unprocessable_content
    end

    mode = Upload::MODES.include?(params.dig(:upload, :mode)) ? params.dig(:upload, :mode) : "append"
    outcome = CsvImport.new(file.read, scenario: @scenario, user: current_user,
                                       separator: params.dig(:upload, :separator), mode: mode).call

    upload = @scenario.uploads.create!(
      user: current_user,
      filename: file.original_filename.to_s.first(200),
      separator: outcome.separator,
      mode: mode,
      status: outcome.fatal? || outcome.rows_ok.zero? ? "rejected" : "validated",
      rows_total: outcome.rows_total,
      rows_ok: outcome.rows_ok,
      rows_failed: outcome.rows_failed,
      error_report: outcome.issues.map(&:to_h),
      series_summary: outcome.series,
      parsed_rows: outcome.valid_rows.map { |r| r.merge(period: r[:period].strftime("%Y-%m")) }
    )
    redirect_to scenario_upload_path(@scenario, upload)
  end

  def show
    authorize @scenario
    @upload = @scenario.uploads.find(params[:id])
  end

  def load
    @upload = @scenario.uploads.find(params[:id])
    unless @upload.loadable?
      return redirect_to scenario_upload_path(@scenario, @upload), alert: "This upload cannot be loaded."
    end

    stats = SeriesIngest.new(@scenario, @upload.parsed_rows, mode: @upload.mode).call
    @upload.update!(status: "loaded", loaded_at: Time.current, parsed_rows: [])
    message = "#{stats.observations} values loaded for #{stats.products_created + stats.products_updated} product(s)"
    message += " (#{stats.products_created} new)" if stats.products_created.positive?
    message += "; #{stats.interpolated} missing month(s) filled by interpolation" if stats.interpolated.positive?
    redirect_to scenario_path(@scenario), notice: "#{message}. You can now run the forecast."
  end
end
