module Admin
  # Orders and subscriptions: find an order by its payment reference, record
  # the bank transfer (→ active, user becomes full) or cancel.
  class SubscriptionsController < BaseController
    before_action :load_subscription, except: :index

    def index
      authorize Subscription
      @status = params[:status].presence_in(Subscription::STATUSES)
      @counts = Subscription.group(:status).count
      @subscriptions = Subscription.includes(:user).search(params[:q]).newest_first
      @subscriptions = @subscriptions.where(status: @status) if @status
      @subscriptions = @subscriptions.page(params[:page]).per(25)
      @bank_details_missing = AppSetting.get(:bank_account).to_s.strip.empty?
    end

    def show
      authorize @subscription
      @history = @subscription.user.subscriptions.newest_first.where.not(id: @subscription.id)
    end

    def record_payment
      authorize @subscription
      PaymentRecorder.new(@subscription, paid_on: payment_date, note: params[:note], recorded_by: current_user).call
      redirect_to admin_subscription_path(@subscription),
                  notice: "Payment recorded. #{@subscription.user.email} has the full version from " \
                          "#{l @subscription.starts_on} to #{l @subscription.ends_on}."
    rescue PaymentRecorder::Error => e
      redirect_to admin_subscription_path(@subscription), alert: e.message
    end

    def cancel
      authorize @subscription, :admin_cancel?
      SubscriptionCanceller.new(@subscription, by: current_user).call
      redirect_to admin_subscription_path(@subscription),
                  notice: "#{@subscription.reference} has been cancelled and #{@subscription.user.email} has been notified."
    end

    private

    def load_subscription
      @subscription = Subscription.find(params[:id])
    end

    def payment_date
      Date.iso8601(params[:paid_on].to_s)
    rescue Date::Error
      nil
    end
  end
end
