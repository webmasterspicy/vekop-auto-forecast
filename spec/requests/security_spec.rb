require "rails_helper"

RSpec.describe "Security: account lock and rate limits" do
  def sign_in_with(email, password)
    post user_session_path, params: { user: { email: email, password: password } }
  end

  describe "account lock after failed sign-ins" do
    let!(:user) { create(:user, email: "target@example.com", password: "password123") }

    it "warns before the last attempt, locks after 10 and e-mails an unlock link that works" do
      9.times { sign_in_with("target@example.com", "wrong-password") }
      expect(response.body).to include("You have one more attempt before your account is locked.")

      perform_enqueued_jobs { sign_in_with("target@example.com", "wrong-password") }
      expect(response.body).to include("Your account is locked after too many failed sign-in attempts")
      expect(user.reload).to be_access_locked

      RateLimits.store.clear # the 11th attempt from this IP would hit the sign-in rate limit
      sign_in_with("target@example.com", "password123")
      expect(response.body).to include("Your account is locked")
      get scenarios_path
      expect(response).to redirect_to(new_user_session_path)

      mail = ActionMailer::Base.deliveries.find { |m| m.subject == "Unlock instructions" }
      expect(mail.to).to eq(["target@example.com"])
      token = mail.body.decoded[/unlock_token=([^"&\s]+)/, 1]

      get user_unlock_path(unlock_token: token)
      expect(response).to redirect_to(new_user_session_path)
      expect(user.reload).not_to be_access_locked

      sign_in_with("target@example.com", "password123")
      get scenarios_path
      expect(response).to have_http_status(:ok)
    end

    it "offers to resend the unlock instructions" do
      get new_user_unlock_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Resend unlock instructions")

      user.lock_access!(send_instructions: false)
      expect { post user_unlock_path, params: { user: { email: "target@example.com" } } }
        .to have_enqueued_mail(Devise::Mailer, :unlock_instructions)
    end

    it "links to the unlock form from the sign-in page" do
      get new_user_session_path

      expect(response.body).to include("unlock instructions", new_user_unlock_path)
    end
  end

  describe "sign-in rate limit" do
    it "allows 10 sign-in attempts per IP address in 3 minutes, then answers 429 with a friendly message" do
      10.times { sign_in_with("nobody@example.com", "whatever") }
      expect(response).to have_http_status(:unprocessable_content)

      sign_in_with("nobody@example.com", "whatever")

      expect(response).to have_http_status(:too_many_requests)
      expect(response.body).to include("Too many sign-in attempts. Please wait a few minutes and try again.")
      expect(response.body).to include('value="nobody@example.com"')

      travel 3.minutes + 1.second do
        create(:user, email: "back@example.com", password: "password123")
        sign_in_with("back@example.com", "password123")
        expect(response).to redirect_to(root_path)
      end
    end

    it "does not limit the sign-in page itself" do
      11.times { get new_user_session_path }

      expect(response).to have_http_status(:ok)
    end
  end

  describe "API rate limit" do
    let(:user) { create(:user, :full, :with_api_token) }

    it "answers 429 in JSON after 300 requests per minute with the same token" do
      Api::V1::BaseController::RATE_LIMIT.times { get api_v1_plans_path, headers: api_headers(user) }
      expect(response).to have_http_status(:ok)

      get api_v1_plans_path, headers: api_headers(user)

      expect(response).to have_http_status(:too_many_requests)
      expect(response.media_type).to eq("application/json")
      expect(response.parsed_body["error"]).to start_with("Rate limit exceeded: at most 300 requests per minute")
      expect(response.headers["Retry-After"]).to eq("60")

      other = create(:user, :full, :with_api_token)
      get api_v1_plans_path, headers: api_headers(other)
      expect(response).to have_http_status(:ok)

      travel 61.seconds do
        get api_v1_plans_path, headers: api_headers(user)
        expect(response).to have_http_status(:ok)
      end
    end
  end
end
