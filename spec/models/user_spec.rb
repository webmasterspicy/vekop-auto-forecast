require "rails_helper"

RSpec.describe User do
  describe "tiers and roles" do
    it "starts as a demo user with the user role" do
      user = described_class.new

      expect(user.tier).to eq("demo")
      expect(user.role).to eq("user")
      expect(user).to be_demo
      expect(user).not_to be_full
      expect(user).not_to be_admin
    end

    it "knows full-tier users and administrators" do
      expect(build(:user, :full)).to be_full
      expect(build(:user, :full)).not_to be_demo
      expect(build(:user, :admin)).to be_admin
      expect(build(:user, :demo)).to be_demo
    end

    it "rejects unknown tiers, roles and company sizes" do
      user = build(:user, tier: "gold", role: "root", company_size: "huge")

      expect(user).not_to be_valid
      expect(user.errors.attribute_names).to include(:tier, :role, :company_size)
    end

    it "requires a name" do
      expect(build(:user, name: "")).not_to be_valid
    end

    it "lists administrators and users with an order waiting for payment" do
      admin = create(:user, :admin)
      ordered = create(:subscription).user
      create(:subscription, :active)
      create(:user, :demo)

      expect(described_class.admins).to contain_exactly(admin)
      expect(described_class.with_pending_order).to contain_exactly(ordered)
      expect(ordered.pending_subscription).to be_pending_payment
    end
  end

  describe "#active_for_authentication?" do
    it "is true for a confirmed, enabled user" do
      expect(create(:user)).to be_active_for_authentication
    end

    it "is false for a disabled user, with the account_disabled message" do
      user = create(:user, :disabled)

      expect(user.active_for_authentication?).to be(false)
      expect(user.inactive_message).to eq(:account_disabled)
    end

    it "is false for an unconfirmed user" do
      user = create(:user, :unconfirmed)

      expect(user.active_for_authentication?).to be(false)
      expect(user.inactive_message).to eq(:unconfirmed)
    end
  end

  describe "#profile_complete?" do
    it "is false while company profile fields are missing" do
      user = build(:user, company: "Acme", phone: "")

      expect(user).not_to be_profile_complete
      expect(user.missing_profile_fields).to eq(%i[job_title phone company_address industry company_size])
    end

    it "is true when every profile field is filled in" do
      user = build(:user, :with_profile)

      expect(user).to be_profile_complete
      expect(user.missing_profile_fields).to be_empty
    end
  end

  describe "API token" do
    it "generates a new random token and enables the API for full users" do
      user = create(:user, :full)

      token = user.generate_api_token!

      expect(token).to match(/\A\h{48}\z/)
      expect(user.reload.api_token).to eq(token)
      expect(user.api_token_generated_at).to be_within(5.seconds).of(Time.current)
      expect(user).to be_api_enabled
      expect(user.generate_api_token!).not_to eq(token)
    end

    it "does not enable the API for demo users even with a token" do
      user = create(:user, :demo)
      user.generate_api_token!

      expect(user).not_to be_api_enabled
    end

    it "revokes the token" do
      user = create(:user, :full, :with_api_token)

      user.revoke_api_token!

      expect(user.reload.api_token).to be_nil
      expect(user.api_token_generated_at).to be_nil
      expect(user).not_to be_api_enabled
    end
  end

  describe "account lock (Devise :lockable)" do
    let(:user) { create(:user) }

    def fail_sign_in(times)
      times.times { user.valid_for_authentication? { false } }
    end

    it "warns before the last attempt and locks after 10 failed sign-ins, e-mailing the unlock link" do
      fail_sign_in(9)
      expect(user.reload).not_to be_access_locked
      expect(user.unauthenticated_message).to eq(:last_attempt)

      expect { fail_sign_in(1) }.to have_enqueued_mail(Devise::Mailer, :unlock_instructions)

      expect(user.reload).to be_access_locked
      expect(user.active_for_authentication?).to be(false)
      expect(user.inactive_message).to eq(:locked)
      expect(described_class.access_locked).to contain_exactly(user)
    end

    it "unlocks by itself after an hour" do
      fail_sign_in(10)

      travel 61.minutes do
        expect(user.reload).not_to be_access_locked
        expect(described_class.access_locked).to be_empty
      end
    end

    it "keeps the disabled message for a disabled account" do
      user.update!(disabled: true, locked_at: Time.current)

      expect(user.inactive_message).to eq(:account_disabled)
    end
  end

  describe "newsletter" do
    it "records when the user opted in and clears it on opt-out" do
      user = create(:user, newsletter: true)
      expect(user.newsletter_subscribed_at).to be_within(5.seconds).of(Time.current)

      user.update!(newsletter: false)
      expect(user.newsletter_subscribed_at).to be_nil

      expect(create(:user).newsletter_subscribed_at).to be_nil
    end

    it "lists confirmed, enabled subscribers" do
      subscriber = create(:user, :newsletter)
      create(:user, :newsletter, :disabled)
      create(:user, :newsletter, :unconfirmed)
      create(:user)

      expect(described_class.newsletter_subscribers).to contain_exactly(subscriber)
    end
  end

  describe "e-mails" do
    it "queues the Devise confirmation e-mail when an unconfirmed user signs up" do
      expect { create(:user, :unconfirmed) }
        .to have_enqueued_mail(Devise::Mailer, :confirmation_instructions)
    end

    it "does not send a confirmation e-mail for a confirmed user" do
      expect { create(:user) }.not_to have_enqueued_mail(Devise::Mailer, :confirmation_instructions)
    end

    it "queues the welcome e-mail once the address is confirmed" do
      user = create(:user, :unconfirmed)

      expect { user.confirm }.to have_enqueued_mail(UserMailer, :welcome).with(user)
    end
  end
end
