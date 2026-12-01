# Master data maintained in the admin area: units of measure and application
# settings (period settings and default parameters).
class CreateMasterData < ActiveRecord::Migration[8.1]
  def change
    create_table :units do |t|
      t.string :code, null: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :units, :code, unique: true

    create_table :app_settings do |t|
      t.string :key, null: false
      t.string :value
      t.timestamps
    end
    add_index :app_settings, :key, unique: true
  end
end
