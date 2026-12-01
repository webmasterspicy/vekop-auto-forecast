# "Forecast ready" notification sent when a forecast run finishes or fails.
class ForecastMailer < ApplicationMailer
  def run_finished(run)
    @run = run
    @scenario = run.scenario
    @user = run.user
    return if @user.nil?

    @results = run.forecast_results.includes(:product).to_a
    subject = run.finished? ? "Your forecast for \"#{@scenario.name}\" is ready" : "Your forecast for \"#{@scenario.name}\" failed"
    mail to: @user.email, subject: subject
  end
end
