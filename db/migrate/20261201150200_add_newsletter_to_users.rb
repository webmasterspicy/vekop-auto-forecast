# Newsletter opt-in (sales funnel, 13 C) and when it was given.
class AddNewsletterToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :newsletter, :boolean, default: false, null: false
    add_column :users, :newsletter_subscribed_at, :datetime
  end
end
