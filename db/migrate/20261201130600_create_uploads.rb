class CreateUploads < ActiveRecord::Migration[8.1]
  def change
    create_table :uploads do |t|
      t.references :scenario, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: true
      t.string  :filename, null: false
      t.string  :separator
      t.string  :mode, null: false, default: "append"
      t.string  :status, null: false, default: "validated"
      t.integer :rows_total, null: false, default: 0
      t.integer :rows_ok, null: false, default: 0
      t.integer :rows_failed, null: false, default: 0
      t.jsonb   :error_report, null: false, default: []
      t.jsonb   :series_summary, null: false, default: []
      t.jsonb   :parsed_rows, null: false, default: []
      t.datetime :loaded_at
      t.timestamps
    end
  end
end
