require "rails_helper"

RSpec.describe "Authentication" do
  describe "signed out" do
    it "redirects the module pages to the sign-in page" do
      [scenarios_path, reporting_path, profile_path, admin_root_path].each do |path|
        get path
        expect(response).to redirect_to(new_user_session_path)
      end
    end

    it "shows the public pages" do
      get root_path
      expect(response).to have_http_status(:ok)

      get api_docs_path
      expect(response).to have_http_status(:ok)

      get new_user_registration_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "registration" do
    let(:params) do
      { user: { name: "New Planner", company: "Acme Kft.", email: "new.planner@example.com",
                password: "secret-pass-1", password_confirmation: "secret-pass-1" } }
    end

    it "creates an unconfirmed demo user and queues the confirmation e-mail" do
      expect { post user_registration_path, params: params }
        .to change(User, :count).by(1)
        .and have_enqueued_mail(Devise::Mailer, :confirmation_instructions)

      user = User.find_by!(email: "new.planner@example.com")
      expect(user).not_to be_confirmed
      expect(user).to be_demo
      expect(user.company).to eq("Acme Kft.")
      expect(response).to redirect_to(root_path)
    end

    it "confirms the address from the e-mail link and sends the welcome e-mail" do
      perform_enqueued_jobs { post user_registration_path, params: params }
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq(["new.planner@example.com"])
      token = mail.body.decoded[/confirmation_token=([^"&\s]+)/, 1]

      expect { get user_confirmation_path(confirmation_token: token) }
        .to have_enqueued_mail(UserMailer, :welcome)

      expect(User.find_by!(email: "new.planner@example.com")).to be_confirmed
    end

    it "rejects an invalid sign-up" do
      params[:user][:password_confirmation] = "something-else"

      expect { post user_registration_path, params: params }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "sign-in" do
    let!(:user) { create(:user, email: "planner@example.com", password: "password123") }

    def sign_in_with(password)
      post user_session_path, params: { user: { email: "planner@example.com", password: password } }
      follow_redirect! if response.redirect?
    end

    it "signs a confirmed user in" do
      sign_in_with("password123")

      get scenarios_path
      expect(response).to have_http_status(:ok)
    end

    it "refuses a disabled user" do
      user.update!(disabled: true)

      sign_in_with("password123")

      expect(response.body).to include("Your account has been disabled")
      get scenarios_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "signs out a user who is disabled while signed in" do
      sign_in user
      get scenarios_path
      expect(response).to have_http_status(:ok)

      user.update!(disabled: true)

      get scenarios_path
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  it "shows the dashboard as the landing page once signed in" do
    sign_in create(:user)

    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Forecasting")
  end
end
