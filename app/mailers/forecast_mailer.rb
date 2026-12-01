class ForecastMailer < ApplicationMailer
  def run_finished(run)
    @run = run
    @scenario = run.scenario
    @user = run.user
    return if @user.nil?

    @results = run.forecast_results.includes(:product).to_a
    if run.finished?
      subject = "Your forecast for \"#{@scenario.name}\" is ready"
    else
      subject = "Your forecast for \"#{@scenario.name}\" failed"
    end
    mail to: @user.email, subject: subject
  end
end
