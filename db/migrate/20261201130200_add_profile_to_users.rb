# Detailed profile users fill in when they ask for the "full" tier.
class AddProfileToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.string   :job_title
      t.string   :phone
      t.string   :company_address
      t.string   :company_tax_number
      t.string   :industry
      t.string   :company_size
      t.string   :erp_system
      t.datetime :upgrade_requested_at
    end
  end
end
