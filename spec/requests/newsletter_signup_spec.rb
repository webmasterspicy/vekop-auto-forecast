require "rails_helper"

RSpec.describe "Newsletter opt-in at registration" do
  def register(newsletter)
    post user_registration_path, params: { user: { name: "Nora", email: "nora@example.com", newsletter: newsletter,
                                                   password: "secret-pass-1", password_confirmation: "secret-pass-1" } }
  end

  it "shows the checkbox on the registration form" do
    get new_user_registration_path

    expect(response.body).to include("user[newsletter]", "Send me the Auto-Forecast newsletter")
  end

  it "records the opt-in with its time" do
    register("1")

    user = User.find_by!(email: "nora@example.com")
    expect(user).to be_newsletter
    expect(user.newsletter_subscribed_at).to be_present
  end

  it "leaves the newsletter off when the box is not ticked" do
    register("0")

    expect(User.find_by!(email: "nora@example.com")).not_to be_newsletter
  end
end
