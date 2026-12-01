require "rails_helper"

RSpec.describe "Forecast runs" do
  let(:user) { create(:user, :full) }
  let(:scenario) { create(:scenario, user: user, horizon: 12) }

  before { sign_in user }

  context "with data" do
    let!(:product) { create(:product, :seasonal_36, scenario: scenario) }

    it "queues a ForecastRunJob; performing it finishes the run and e-mails the user" do
      expect { post scenario_forecast_runs_path(scenario), params: { horizon: 6 } }
        .to change(scenario.forecast_runs, :count).by(1)

      run = scenario.forecast_runs.first
      assert_enqueued_with(job: ForecastRunJob, args: [run.id], queue: "forecasts")
      expect(response).to redirect_to(scenario_forecast_run_path(scenario, run))
      expect(run).to have_attributes(status: "queued", horizon: 6, user: user, source: "web", products_total: 1)
      expect(run.job_id).to be_present
      expect(scenario.reload.horizon).to eq(6)

      expect { perform_enqueued_jobs(only: ForecastRunJob) }
        .to have_enqueued_mail(ForecastMailer, :run_finished).with(run)

      expect(run.reload).to be_finished
      expect(run.forecast_results.first.forecast_values.size).to eq(6)
      expect(scenario.latest_run).to eq(run)
    end

    it "shows the run's progress as HTML and JSON" do
      run = ForecastRunJob.enqueue(scenario: scenario, user: user, horizon: 6)

      get scenario_forecast_run_path(scenario, run)
      expect(response).to have_http_status(:ok)

      get scenario_forecast_run_path(scenario, run, format: :json)
      expect(response.parsed_body).to include("id" => run.id, "status" => "queued", "progress" => 0,
                                              "redirect_to" => nil)

      ForecastRunner.new(run).call
      get scenario_forecast_run_path(scenario, run, format: :json)
      expect(response.parsed_body).to include("status" => "finished", "progress" => 100,
                                              "redirect_to" => scenario_path(scenario))
    end

    it "does not queue a second run while one is pending" do
      pending_run = ForecastRunJob.enqueue(scenario: scenario, user: user, horizon: 6)

      expect { post scenario_forecast_runs_path(scenario), params: { horizon: 6 } }
        .not_to change(ForecastRun, :count)
      expect(response).to redirect_to(scenario_forecast_run_path(scenario, pending_run))
    end

    it "rejects a horizon outside 1..max_horizon" do
      [0, 25].each do |horizon|
        expect { post scenario_forecast_runs_path(scenario), params: { horizon: horizon } }
          .not_to have_enqueued_job(ForecastRunJob)
        expect(flash[:alert]).to eq("The horizon must be between 1 and 24 months.")
      end
    end
  end

  it "asks for data before the first run" do
    post scenario_forecast_runs_path(scenario), params: { horizon: 6 }

    expect(response).to redirect_to(scenario_path(scenario))
    expect(flash[:alert]).to eq("Upload data before running the forecast.")
    expect(ForecastRun.count).to eq(0)
  end

  it "skips a job whose run is no longer queued" do
    run = create(:forecast_run, :finished, scenario: scenario)

    expect { ForecastRunJob.perform_now(run.id) }.not_to have_enqueued_mail(ForecastMailer, :run_finished)
    expect { ForecastRunJob.perform_now(0) }.not_to raise_error
  end

  it "e-mails the user when the run fails" do
    create(:product, :short_8, scenario: scenario)
    run = ForecastRunJob.enqueue(scenario: scenario, user: user, horizon: 6)
    allow(ForecastEngine).to receive(:forecast).and_raise(RuntimeError, "engine exploded")

    perform_enqueued_jobs(only: ForecastRunJob)

    expect(run.reload).to be_failed
    mail = ForecastMailer.run_finished(run)
    expect(mail.subject).to eq("Your forecast for \"#{scenario.name}\" failed")
  end
end
