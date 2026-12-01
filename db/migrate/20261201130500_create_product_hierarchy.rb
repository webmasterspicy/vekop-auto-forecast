class CreateProductHierarchy < ActiveRecord::Migration[8.1]
  def change
    create_table :product_groups do |t|
      t.references :scenario, null: false, foreign_key: { on_delete: :cascade }
      t.references :parent, foreign_key: { to_table: :product_groups, on_delete: :nullify }
      t.string :code, null: false
      t.string :name, null: false
      t.string :seasonality_setting, null: false, default: "auto"
      t.timestamps
    end
    add_index :product_groups, [:scenario_id, :code], unique: true

    create_table :products do |t|
      t.references :scenario, null: false, foreign_key: { on_delete: :cascade }
      t.references :product_group, foreign_key: { on_delete: :nullify }
      t.references :unit, foreign_key: { on_delete: :nullify }
      t.string :code, null: false
      t.string :name, null: false
      t.string :seasonality_setting, null: false, default: "auto"
      t.timestamps
    end
    add_index :products, [:scenario_id, :code], unique: true

    create_table :observations do |t|
      t.references :product, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.date    :period, null: false
      t.decimal :value, precision: 18, scale: 4, null: false
      t.boolean :interpolated, null: false, default: false
    end
    add_index :observations, [:product_id, :period], unique: true

    create_table :seasonal_indices do |t|
      t.references :product, foreign_key: { on_delete: :cascade }
      t.references :product_group, foreign_key: { on_delete: :cascade }
      t.integer :month, null: false
      t.decimal :index_value, precision: 10, scale: 5, null: false
      t.string  :source, null: false, default: "user"
      t.timestamps
    end
    add_check_constraint :seasonal_indices, "month BETWEEN 1 AND 12", name: "seasonal_indices_month_range"
    add_check_constraint :seasonal_indices, "(product_id IS NULL) <> (product_group_id IS NULL)",
                         name: "seasonal_indices_one_owner"
  end
end
