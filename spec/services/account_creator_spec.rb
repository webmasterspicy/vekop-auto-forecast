require "rails_helper"

RSpec.describe AccountCreator do
  let(:attributes) { { name: "Bea Planner", email: "bea@example.com", company: "Bea Kft.", tier: "full", role: "user" } }

  it "creates a confirmed account with a random password and e-mails a set-password link" do
    user = nil
    expect { user = described_class.new(attributes).call }
      .to change(User, :count).by(1)
      .and have_enqueued_mail(UserMailer, :account_created)
      .and not_have_enqueued_mail(Devise::Mailer, :confirmation_instructions)
      .and not_have_enqueued_mail(UserMailer, :welcome)

    expect(user).to be_persisted
    expect(user).to be_confirmed
    expect(user).to have_attributes(name: "Bea Planner", company: "Bea Kft.", tier: "full", role: "user")
    expect(user.reset_password_token).to be_present
    expect(user.reset_password_period_valid?).to be(true)
    expect(user.valid_password?("password123")).to be(false)
  end

  it "sends a token that opens the reset-password form" do
    perform_enqueued_jobs { described_class.new(attributes).call }

    token = ActionMailer::Base.deliveries.last.body.decoded[/reset_password_token=([^"&\s]+)/, 1]
    user = User.find_by!(email: "bea@example.com")

    expect(User.with_reset_password_token(token)).to eq(user)
  end

  it "returns the unsaved user with errors for invalid input" do
    create(:user, email: "bea@example.com")

    user = described_class.new(attributes).call

    expect(user).not_to be_persisted
    expect(user.errors[:email]).to include("has already been taken")
  end
end
