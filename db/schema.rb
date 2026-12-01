# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_01_160100) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "app_settings", force: :cascade do |t|
    t.string "key", null: false
    t.string "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_app_settings_on_key", unique: true
  end

  create_table "forecast_results", force: :cascade do |t|
    t.bigint "forecast_run_id", null: false
    t.bigint "product_id", null: false
    t.string "status", null: false
    t.string "method"
    t.string "method_label"
    t.jsonb "params", default: {}, null: false
    t.decimal "accuracy", precision: 10, scale: 4
    t.string "accuracy_metric"
    t.string "length_category", null: false
    t.integer "observations_count", default: 0, null: false
    t.integer "holdout"
    t.boolean "seasonal", default: false, null: false
    t.string "seasonality_source"
    t.jsonb "seasonality_test"
    t.jsonb "seasonal_indices"
    t.jsonb "candidate_scores", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "method_source"
    t.text "method_note"
    t.date "history_start"
    t.index ["forecast_run_id", "product_id"], name: "index_forecast_results_on_forecast_run_id_and_product_id", unique: true
    t.index ["product_id"], name: "index_forecast_results_on_product_id"
  end

  create_table "forecast_runs", force: :cascade do |t|
    t.bigint "scenario_id", null: false
    t.bigint "user_id"
    t.string "status", default: "queued", null: false
    t.string "source", default: "web", null: false
    t.integer "horizon", null: false
    t.jsonb "product_ids", default: [], null: false
    t.string "job_id"
    t.integer "products_total", default: 0, null: false
    t.integer "products_done", default: 0, null: false
    t.text "error_message"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["scenario_id", "status"], name: "index_forecast_runs_on_scenario_id_and_status"
    t.index ["scenario_id"], name: "index_forecast_runs_on_scenario_id"
    t.index ["user_id"], name: "index_forecast_runs_on_user_id"
  end

  create_table "forecast_values", force: :cascade do |t|
    t.bigint "forecast_result_id", null: false
    t.date "period", null: false
    t.decimal "engine_value", precision: 18, scale: 4
    t.decimal "user_value", precision: 18, scale: 4
    t.boolean "is_break", default: false, null: false
    t.index ["forecast_result_id", "period"], name: "index_forecast_values_on_forecast_result_id_and_period", unique: true
  end

  create_table "observations", force: :cascade do |t|
    t.bigint "product_id", null: false
    t.date "period", null: false
    t.decimal "value", precision: 18, scale: 4, null: false
    t.boolean "interpolated", default: false, null: false
    t.index ["product_id", "period"], name: "index_observations_on_product_id_and_period", unique: true
  end

  create_table "product_groups", force: :cascade do |t|
    t.bigint "scenario_id", null: false
    t.bigint "parent_id"
    t.string "code", null: false
    t.string "name", null: false
    t.string "seasonality_setting", default: "auto", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "method_setting", default: "auto", null: false
    t.date "history_start"
    t.index ["parent_id"], name: "index_product_groups_on_parent_id"
    t.index ["scenario_id", "code"], name: "index_product_groups_on_scenario_id_and_code", unique: true
    t.index ["scenario_id"], name: "index_product_groups_on_scenario_id"
  end

  create_table "products", force: :cascade do |t|
    t.bigint "scenario_id", null: false
    t.bigint "product_group_id"
    t.bigint "unit_id"
    t.string "code", null: false
    t.string "name", null: false
    t.string "seasonality_setting", default: "auto", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "method_setting", default: "auto", null: false
    t.date "history_start"
    t.index ["product_group_id"], name: "index_products_on_product_group_id"
    t.index ["scenario_id", "code"], name: "index_products_on_scenario_id_and_code", unique: true
    t.index ["scenario_id"], name: "index_products_on_scenario_id"
    t.index ["unit_id"], name: "index_products_on_unit_id"
  end

  create_table "scenarios", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.text "description"
    t.integer "horizon", default: 12, null: false
    t.string "status", default: "active", null: false
    t.bigint "copied_from_id"
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["copied_from_id"], name: "index_scenarios_on_copied_from_id"
    t.index ["user_id", "status"], name: "index_scenarios_on_user_id_and_status"
    t.index ["user_id"], name: "index_scenarios_on_user_id"
  end

  create_table "seasonal_indices", force: :cascade do |t|
    t.bigint "product_id"
    t.bigint "product_group_id"
    t.integer "month", null: false
    t.decimal "index_value", precision: 10, scale: 5, null: false
    t.string "source", default: "user", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_group_id"], name: "index_seasonal_indices_on_product_group_id"
    t.index ["product_id"], name: "index_seasonal_indices_on_product_id"
    t.check_constraint "(product_id IS NULL) <> (product_group_id IS NULL)", name: "seasonal_indices_one_owner"
    t.check_constraint "month >= 1 AND month <= 12", name: "seasonal_indices_month_range"
  end

  create_table "subscriptions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "period", null: false
    t.integer "months", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.string "currency", null: false
    t.string "status", default: "pending_payment", null: false
    t.string "reference", null: false
    t.string "payment_method", default: "bank_transfer", null: false
    t.date "payment_due_on"
    t.date "paid_on"
    t.text "payment_note"
    t.bigint "recorded_by_id"
    t.date "starts_on"
    t.date "ends_on"
    t.datetime "reminder_sent_at"
    t.datetime "expired_at"
    t.datetime "cancelled_at"
    t.bigint "cancelled_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cancelled_by_id"], name: "index_subscriptions_on_cancelled_by_id"
    t.index ["recorded_by_id"], name: "index_subscriptions_on_recorded_by_id"
    t.index ["reference"], name: "index_subscriptions_on_reference", unique: true
    t.index ["status", "ends_on"], name: "index_subscriptions_on_status_and_ends_on"
    t.index ["user_id"], name: "index_subscriptions_on_user_id"
    t.check_constraint "months > 0", name: "subscriptions_months_positive"
    t.check_constraint "status::text = ANY (ARRAY['pending_payment'::character varying, 'active'::character varying, 'expired'::character varying, 'cancelled'::character varying]::text[])", name: "subscriptions_status_values"
  end

  create_table "units", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_units_on_code", unique: true
  end

  create_table "uploads", force: :cascade do |t|
    t.bigint "scenario_id", null: false
    t.bigint "user_id", null: false
    t.string "filename", null: false
    t.string "separator"
    t.string "mode", default: "append", null: false
    t.string "status", default: "validated", null: false
    t.integer "rows_total", default: 0, null: false
    t.integer "rows_ok", default: 0, null: false
    t.integer "rows_failed", default: 0, null: false
    t.jsonb "error_report", default: [], null: false
    t.jsonb "series_summary", default: [], null: false
    t.jsonb "parsed_rows", default: [], null: false
    t.datetime "loaded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["scenario_id"], name: "index_uploads_on_scenario_id"
    t.index ["user_id"], name: "index_uploads_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.string "name", default: "", null: false
    t.string "company"
    t.string "tier", default: "demo", null: false
    t.string "role", default: "user", null: false
    t.boolean "disabled", default: false, null: false
    t.string "api_token"
    t.datetime "api_token_generated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "job_title"
    t.string "phone"
    t.string "company_address"
    t.string "company_tax_number"
    t.string "industry"
    t.string "company_size"
    t.string "erp_system"
    t.datetime "upgrade_requested_at"
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.boolean "newsletter", default: false, null: false
    t.datetime "newsletter_subscribed_at"
    t.index ["api_token"], name: "index_users_on_api_token", unique: true
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  add_foreign_key "forecast_results", "forecast_runs", on_delete: :cascade
  add_foreign_key "forecast_results", "products", on_delete: :cascade
  add_foreign_key "forecast_runs", "scenarios", on_delete: :cascade
  add_foreign_key "forecast_runs", "users", on_delete: :nullify
  add_foreign_key "forecast_values", "forecast_results", on_delete: :cascade
  add_foreign_key "observations", "products", on_delete: :cascade
  add_foreign_key "product_groups", "product_groups", column: "parent_id", on_delete: :nullify
  add_foreign_key "product_groups", "scenarios", on_delete: :cascade
  add_foreign_key "products", "product_groups", on_delete: :nullify
  add_foreign_key "products", "scenarios", on_delete: :cascade
  add_foreign_key "products", "units", on_delete: :nullify
  add_foreign_key "scenarios", "scenarios", column: "copied_from_id", on_delete: :nullify
  add_foreign_key "scenarios", "users"
  add_foreign_key "seasonal_indices", "product_groups", on_delete: :cascade
  add_foreign_key "seasonal_indices", "products", on_delete: :cascade
  add_foreign_key "subscriptions", "users", column: "cancelled_by_id", on_delete: :nullify
  add_foreign_key "subscriptions", "users", column: "recorded_by_id", on_delete: :nullify
  add_foreign_key "subscriptions", "users", on_delete: :cascade
  add_foreign_key "uploads", "scenarios", on_delete: :cascade
  add_foreign_key "uploads", "users"
end
