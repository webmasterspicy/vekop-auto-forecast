class CreateForecasts < ActiveRecord::Migration[8.1]
  def change
    create_table :forecast_runs do |t|
      t.references :scenario, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string   :status, null: false, default: "queued"
      t.string   :source, null: false, default: "web"
      t.integer  :horizon, null: false
      t.jsonb    :product_ids, null: false, default: []
      t.string   :job_id
      t.integer  :products_total, null: false, default: 0
      t.integer  :products_done, null: false, default: 0
      t.text     :error_message
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end
    add_index :forecast_runs, [:scenario_id, :status]

    create_table :forecast_results do |t|
      t.references :forecast_run, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :product, null: false, foreign_key: { on_delete: :cascade }
      t.string  :status, null: false
      t.string  :method
      t.string  :method_label
      t.jsonb   :params, null: false, default: {}
      t.decimal :accuracy, precision: 10, scale: 4
      t.string  :accuracy_metric
      t.string  :length_category, null: false
      t.integer :observations_count, null: false, default: 0
      t.integer :holdout
      t.boolean :seasonal, null: false, default: false
      t.string  :seasonality_source
      t.jsonb   :seasonality_test
      t.jsonb   :seasonal_indices
      t.jsonb   :candidate_scores, null: false, default: []
      t.timestamps
    end
    add_index :forecast_results, [:forecast_run_id, :product_id], unique: true

    create_table :forecast_values do |t|
      t.references :forecast_result, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.date    :period, null: false
      t.decimal :engine_value, precision: 18, scale: 4
      t.decimal :user_value, precision: 18, scale: 4
      t.boolean :is_break, null: false, default: false
    end
    add_index :forecast_values, [:forecast_result_id, :period], unique: true
  end
end
