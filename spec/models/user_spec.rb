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

    it "lists administrators and pending upgrade requests" do
      admin = create(:user, :admin)
      requested = create(:user, :demo, upgrade_requested_at: 1.day.ago)
      create(:user, :full, upgrade_requested_at: 1.day.ago)
      create(:user, :demo)

      expect(described_class.admins).to contain_exactly(admin)
      expect(described_class.pending_upgrade).to contain_exactly(requested)
      expect(requested).to be_upgrade_requested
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
