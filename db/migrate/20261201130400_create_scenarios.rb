# A scenario is a named forecast plan. The UI calls it a "Plan"; the code calls
# it a scenario so it does not clash with subscription plans.
class CreateScenarios < ActiveRecord::Migration[8.1]
  def change
    create_table :scenarios do |t|
      t.references :user, null: false, foreign_key: true
      t.string  :name, null: false
      t.text    :description
      t.integer :horizon, null: false, default: 12
      t.string  :status, null: false, default: "active"
      t.references :copied_from, foreign_key: { to_table: :scenarios, on_delete: :nullify }
      t.datetime :archived_at
      t.timestamps
    end
    add_index :scenarios, [:user_id, :status]
  end
end
