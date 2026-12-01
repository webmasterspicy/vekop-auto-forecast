require "rails_helper"

RSpec.describe "Admin area" do
  let(:admin) { create(:user, :admin, email: "admin@example.test") }
  let(:member) { create(:user, :demo, email: "member@example.test", name: "Member") }

  context "as a regular user" do
    before { sign_in member }

    it "redirects away from every admin page" do
      [admin_root_path, admin_users_path, admin_settings_path, admin_units_path].each do |path|
        get path
        expect(response).to redirect_to(root_path)
        expect(flash[:alert]).to eq("The admin area is only available to administrators.")
      end
    end

    it "cannot change users" do
      patch admin_user_path(member), params: { user: { tier: "full", role: "admin" } }

      expect(member.reload).to have_attributes(tier: "demo", role: "user")
    end
  end

  context "as an administrator" do
    before { sign_in admin }

    it "shows the dashboard and the user directory" do
      member

      get admin_root_path
      expect(response).to have_http_status(:ok)

      get admin_users_path, params: { q: "member", tier: "demo" }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("member@example.test")

      get admin_user_path(member)
      expect(response).to have_http_status(:ok)

      get edit_admin_user_path(member)
      expect(response).to have_http_status(:ok)
    end

    it "changes a user's tier and e-mails the user" do
      expect { patch admin_user_path(member), params: { user: { tier: "full" } } }
        .to have_enqueued_mail(UserMailer, :tier_changed).with(member)

      expect(response).to redirect_to(admin_user_path(member))
      expect(member.reload).to be_full
    end

    it "does not e-mail the user when the tier stays the same" do
      expect { patch admin_user_path(member), params: { user: { name: "Renamed", tier: "demo" } } }
        .not_to have_enqueued_mail(UserMailer, :tier_changed)

      expect(member.reload.name).to eq("Renamed")
    end

    it "disables and re-enables another user" do
      post toggle_disabled_admin_user_path(member)
      expect(member.reload).to be_disabled
      expect(flash[:notice]).to eq("member@example.test has been disabled.")

      post toggle_disabled_admin_user_path(member)
      expect(member.reload).not_to be_disabled
    end

    it "cannot disable or demote itself" do
      post toggle_disabled_admin_user_path(admin)

      expect(flash[:alert]).to eq("You are not allowed to do that.")
      expect(admin.reload).not_to be_disabled

      patch admin_user_path(admin), params: { user: { role: "user", disabled: "1", name: "Still admin" } }

      expect(admin.reload).to have_attributes(role: "admin", disabled: false, name: "Still admin")
    end

    describe "settings" do
      it "saves valid settings" do
        get admin_settings_path
        expect(response).to have_http_status(:ok)

        patch admin_settings_path, params: { settings: { max_horizon: "18", currency: "EUR" } }

        expect(response).to redirect_to(admin_settings_path)
        expect(AppSetting.get(:max_horizon)).to eq(18)
        expect(AppSetting.get(:currency)).to eq("EUR")
      end

      it "saves nothing when one value is out of range" do
        patch admin_settings_path, params: { settings: { default_horizon: "6", max_horizon: "30" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(AppSetting.get(:default_horizon)).to eq(12)
        expect(AppSetting.get(:max_horizon)).to eq(24)
      end
    end

    describe "units" do
      it "creates, updates and deletes a unit" do
        get admin_units_path
        expect(response).to have_http_status(:ok)

        post admin_units_path, params: { unit: { code: "kg", name: "Kilogram" } }
        unit = Unit.find_by!(code: "kg")

        patch admin_unit_path(unit), params: { unit: { name: "Kilogramme" } }
        expect(unit.reload.name).to eq("Kilogramme")

        delete admin_unit_path(unit)
        expect(Unit.exists?(unit.id)).to be(false)
      end
    end
  end
end
