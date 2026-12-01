# Runs a forecast in the background (Sidekiq) and sends the "forecast ready"
# e-mail when it is done.
class ForecastRunJob < ApplicationJob
  queue_as :forecasts

  def perform(run_id)
    run = ForecastRun.find_by(id: run_id)
    return if run.nil? || !run.queued?

    ForecastRunner.new(run).call
    ForecastMailer.run_finished(run).deliver_later if run.user
  end

  # Creates a run and queues it. Returns the run.
  def self.enqueue(scenario:, user:, horizon:, product_ids: [], source: "web")
    run = scenario.forecast_runs.create!(user: user, horizon: horizon, product_ids: product_ids, source: source,
                                         products_total: product_ids.presence&.size || scenario.products.count)
    job = perform_later(run.id)
    run.update_columns(job_id: job.provider_job_id || job.job_id)
    run
  end
end
