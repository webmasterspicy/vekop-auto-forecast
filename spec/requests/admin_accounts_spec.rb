require "rails_helper"

RSpec.describe "Admin: creating, unlocking and exporting users" do
  let(:admin) { create(:user, :admin) }

  before { sign_in admin }

  describe "new user (password sending)" do
    let(:params) { { user: { name: "Csaba New", email: "csaba@example.com", company: "New Kft.", tier: "full", role: "user" } } }

    it "creates a confirmed account and e-mails a link to set the password" do
      get new_admin_user_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Create user and send e-mail", "valid for 6 hours")

      expect { post admin_users_path, params: params }
        .to change(User, :count).by(1)
        .and have_enqueued_mail(UserMailer, :account_created)

      user = User.find_by!(email: "csaba@example.com")
      expect(response).to redirect_to(admin_user_path(user))
      expect(user).to be_confirmed
      expect(user).to have_attributes(name: "Csaba New", company: "New Kft.", tier: "full", role: "user")
    end

    it "lets the new user set a password from the e-mail and sign in" do
      perform_enqueued_jobs { post admin_users_path, params: params }
      token = ActionMailer::Base.deliveries.last.body.decoded[/reset_password_token=([^"&\s]+)/, 1]
      sign_out admin

      get edit_user_password_path(reset_password_token: token)
      expect(response).to have_http_status(:ok)

      put user_password_path, params: { user: { reset_password_token: token, password: "my-new-pass-1",
                                                 password_confirmation: "my-new-pass-1" } }

      expect(User.find_by!(email: "csaba@example.com").valid_password?("my-new-pass-1")).to be(true)
      get scenarios_path
      expect(response).to have_http_status(:ok)
    end

    it "shows the form again for invalid input" do
      expect { post admin_users_path, params: { user: { name: "", email: "bad" } } }.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "is not available to regular users" do
      sign_in create(:user)

      post admin_users_path, params: params

      expect(User.exists?(email: "csaba@example.com")).to be(false)
    end
  end

  describe "account lock" do
    it "shows a locked account and unlocks it" do
      locked = create(:user, :locked, email: "locked@example.com")

      get admin_users_path(status: "locked")
      expect(response.body).to include("locked@example.com")

      get admin_user_path(locked)
      expect(response.body).to include("Unlock account", "Locked since")

      post unlock_admin_user_path(locked)

      expect(flash[:notice]).to eq("locked@example.com has been unlocked.")
      expect(locked.reload).not_to be_access_locked
      expect(locked.failed_attempts).to eq(0)
    end
  end

  describe "newsletter" do
    let!(:subscriber) { create(:user, :newsletter, email: "news@example.com", name: "News Reader", company: "News Kft.") }
    let!(:other) { create(:user, email: "quiet@example.com") }

    it "filters the user list by newsletter opt-in" do
      get admin_users_path(newsletter: "yes")
      expect(response.body).to include("news@example.com")
      expect(response.body).not_to include("quiet@example.com")

      get admin_users_path(newsletter: "no")
      expect(response.body).to include("quiet@example.com")
      expect(response.body).not_to include("news@example.com")
    end

    it "exports confirmed, enabled subscribers as CSV" do
      create(:user, :newsletter, :disabled, email: "gone@example.com")

      get newsletter_export_admin_users_path(format: :csv)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"]).to include("newsletter-#{Date.current.iso8601}.csv")
      rows = CSV.parse(response.body)
      expect(rows.first).to eq(%w[email name company tier subscribed_at])
      expect(rows.drop(1).map(&:first)).to eq(["news@example.com"])
      expect(rows[1][1..3]).to eq(["News Reader", "News Kft.", "demo"])
    end
  end

  it "filters users with an order waiting for payment" do
    ordered = create(:subscription).user
    create(:user, email: "nothing@example.com")

    get admin_users_path(status: "payment")

    expect(response.body).to include(ordered.email)
    expect(response.body).not_to include("nothing@example.com")
  end
end
