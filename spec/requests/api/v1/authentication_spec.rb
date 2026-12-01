require "rails_helper"

RSpec.describe "API v1 authentication" do
  def get_plans(headers = {})
    get api_v1_plans_path, headers: headers
  end

  it "answers 401 without a token" do
    get_plans

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body).to eq("error" => "Missing or invalid API token")
  end

  it "answers 401 with an unknown token" do
    get_plans("Authorization" => "Token token=not-a-real-token")

    expect(response).to have_http_status(:unauthorized)
  end

  it "answers 401 with a revoked token" do
    user = create(:user, :full, :with_api_token)
    headers = api_headers(user)
    user.revoke_api_token!

    get_plans(headers)

    expect(response).to have_http_status(:unauthorized)
  end

  it "answers 403 for a demo-tier user" do
    get_plans(api_headers(create(:user, :demo, :with_api_token)))

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).to eq("error" => "API access is part of the full version")
  end

  it "answers 403 for a disabled user" do
    get_plans(api_headers(create(:user, :full, :disabled, :with_api_token)))

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).to eq("error" => "This account is disabled")
  end

  it "lets a full-tier user in" do
    get_plans(api_headers(create(:user, :full, :with_api_token)))

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
  end

  it "does not accept a web session instead of a token" do
    sign_in create(:user, :full, :with_api_token)

    get_plans

    expect(response).to have_http_status(:unauthorized)
  end

  it "serves the Swagger description without authentication" do
    get api_v1_swagger_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/x-yaml")
    expect(response.body).to include('swagger: "2.0"')
  end
end
