class AdminMailer < ApplicationMailer
  def upgrade_requested(admin, user)
    @admin = admin
    @user = user
    mail to: admin.email, subject: "Upgrade request: #{user.display_name} (#{user.company})"
  end
end
