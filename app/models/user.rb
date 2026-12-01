# The application's user and role directory (the "Active Directory" of the
# grant application): accounts, roles (user/admin) and tiers (demo/full).
class User < ApplicationRecord
  TIERS = %w[demo full].freeze
  ROLES = %w[user admin].freeze
  PROFILE_FIELDS = %i[company job_title phone company_address industry company_size].freeze
  COMPANY_SIZES = ["1-9", "10-49", "50-249", "250+"].freeze

  # :lockable locks the account after 10 failed sign-ins (config/initializers/devise.rb).
  devise :database_authenticatable, :registerable, :recoverable, :rememberable,
         :validatable, :confirmable, :trackable, :lockable

  has_many :scenarios, dependent: :destroy
  has_many :uploads, dependent: :destroy
  has_many :forecast_runs, dependent: :nullify
  has_many :subscriptions, dependent: :destroy

  validates :name, presence: true, length: { maximum: 120 }
  validates :tier, inclusion: { in: TIERS }
  validates :role, inclusion: { in: ROLES }
  validates :company_size, inclusion: { in: COMPANY_SIZES }, allow_blank: true

  scope :admins, -> { where(role: "admin") }
  scope :with_pending_order, -> { where(id: Subscription.pending_payment.select(:user_id)) }
  # Locked after failed sign-ins, and not yet unlocked by the time limit.
  scope :access_locked, -> { where(locked_at: unlock_in.ago..) }
  # Confirmed, enabled accounts that opted in to the newsletter.
  scope :newsletter_subscribers, -> { where(newsletter: true, disabled: false).where.not(confirmed_at: nil) }
  scope :search, lambda { |term|
    next all if term.blank?

    like = "%#{sanitize_sql_like(term.strip)}%"
    where("users.email ILIKE :q OR users.name ILIKE :q OR users.company ILIKE :q", q: like)
  }

  def admin? = role == "admin"
  def full? = tier == "full"
  def demo? = tier == "demo"

  def profile_complete?
    PROFILE_FIELDS.all? { |field| self[field].present? }
  end

  def missing_profile_fields
    PROFILE_FIELDS.reject { |field| self[field].present? }
  end

  def api_enabled? = full? && api_token.present?

  def generate_api_token!
    update!(api_token: SecureRandom.hex(24), api_token_generated_at: Time.current)
    api_token
  end

  def revoke_api_token!
    update!(api_token: nil, api_token_generated_at: nil)
  end

  # ---- Subscription (full version) ----------------------------------------
  # The paid subscription covering +date+, if any. A full-tier user without
  # one was set to full by an administrator.
  def current_subscription(date = Date.current)
    subscriptions.covering(date).order(:ends_on).last
  end

  def pending_subscription = subscriptions.pending_payment.newest_first.first

  # Last day of the paid periods, renewals included.
  def subscribed_until = subscriptions.active.maximum(:ends_on)

  def display_name = name.presence || email

  # Disabled accounts cannot sign in (admin "disable user").
  def active_for_authentication?
    super && !disabled?
  end

  def inactive_message
    disabled? ? :account_disabled : super
  end

  # Devise e-mails go through Active Job (Sidekiq) like every other e-mail.
  def send_devise_notification(notification, *args)
    devise_mailer.send(notification, self, *args).deliver_later
  end

  # Welcome e-mail once the address is confirmed.
  def after_confirmation
    UserMailer.welcome(self).deliver_later
  end

  # Newsletter opt-in: remember when it was given (cleared on opt-out).
  before_save if: :will_save_change_to_newsletter? do
    self.newsletter_subscribed_at = newsletter? ? Time.current : nil
  end
end
