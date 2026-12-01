require "rails_helper"

RSpec.describe "Profile" do
  let(:user) { create(:user, :demo) }

  before { sign_in user }

  it "shows and updates the profile" do
    get profile_path
    expect(response).to have_http_status(:ok)

    get edit_profile_path
    expect(response).to have_http_status(:ok)

    patch profile_path, params: { user: { job_title: "Planner", company_size: "10-49" } }

    expect(response).to redirect_to(profile_path)
    expect(user.reload).to have_attributes(job_title: "Planner", company_size: "10-49")
  end

  describe "upgrade request" do
    it "asks for the company profile first" do
      post request_upgrade_profile_path

      expect(response).to redirect_to(edit_profile_path(upgrade: 1))
      expect(user.reload.upgrade_requested_at).to be_nil
    end

    it "records the request and e-mails the user and the administrators" do
      user.update!(attributes_for(:user, :with_profile).slice(*User::PROFILE_FIELDS))
      admin = create(:user, :admin)

      expect { post request_upgrade_profile_path }
        .to have_enqueued_mail(UserMailer, :upgrade_received).with(user)
        .and have_enqueued_mail(AdminMailer, :upgrade_requested).with(admin, user)

      expect(user.reload).to be_upgrade_requested
    end
  end

  describe "API token" do
    it "is not available on the demo tier" do
      post api_token_profile_path

      expect(flash[:alert]).to eq("API access is part of the full version.")
      expect(user.reload.api_token).to be_nil
    end

    context "on the full tier" do
      let(:user) { create(:user, :full) }

      it "is generated and revoked" do
        post api_token_profile_path
        expect(user.reload.api_token).to be_present

        delete api_token_profile_path
        expect(user.reload.api_token).to be_nil
      end
    end
  end
end
