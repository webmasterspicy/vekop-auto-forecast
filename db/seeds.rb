# Demo data for local development and review: three accounts, master data,
# and plans built from the CSV files in data/samples, with forecasts already
# run. Runs automatically on the first `docker compose up` (db:prepare) and
# can be re-run with `bin/rails db:seed` (it does nothing if the demo
# accounts already exist).
#
# Demo accounts (local test values only; change them anywhere else):
#   admin@example.com / password123   administrator, full tier
#   full@example.com  / password123   full tier ("Demo Kft." sales planner)
#   demo@example.com  / password123   free demo tier
SAMPLES = Rails.root.join("data/samples")
PASSWORD = ENV.fetch("SEED_PASSWORD", "password123")

# db:prepare also seeds a newly created test database; the specs build their own data.
return if Rails.env.test?

if User.exists?(email: "admin@example.com")
  puts "Seed data already present – nothing to do."
  return
end

def seed_user(email, **attrs)
  User.new(email: email, password: PASSWORD, password_confirmation: PASSWORD, **attrs).tap do |user|
    user.skip_confirmation!
    user.save!
  end
end

def load_csv(scenario, user, file, mode: "replace")
  outcome = CsvImport.new(File.read(SAMPLES.join(file)), scenario: scenario, user: user, mode: mode).call
  raise "#{file}: #{outcome.issues.map(&:message).join('; ')}" if outcome.fatal?

  SeriesIngest.new(scenario, outcome.valid_rows, mode: mode).call
end

def run_forecast(scenario, user)
  run = scenario.forecast_runs.create!(user: user, horizon: scenario.horizon, source: "seed",
                                       products_total: scenario.products.count)
  ForecastRunner.new(run).call
  raise "Forecast failed for #{scenario.name}: #{run.error_message}" if run.failed?

  run
end

ActiveRecord::Base.transaction do
  # ---- Master data ----------------------------------------------------------
  [%w[pcs Pieces], %w[kg Kilogram], %w[l Litre], ["kHUF", "Thousand forints"], %w[EUR Euro], %w[kWh Kilowatt-hour],
   ["m3", "Cubic metre"]].each do |code, name|
    Unit.find_or_create_by!(code: code) { |unit| unit.name = name }
  end
  AppSetting::DEFINITIONS.each_value { |d| AppSetting.find_or_create_by!(key: d.key) { |s| s.value = d.default.to_s } }
  AppSetting.set(:currency, "kHUF")

  # ---- Accounts ---------------------------------------------------------------
  seed_user("admin@example.com", name: "Administrator", company: "Spicy Analytics Kft.", role: "admin", tier: "full")
  full = seed_user("full@example.com", name: "Anna Kovács", company: "Demo Kft.", tier: "full",
                                       job_title: "Sales planning manager", phone: "+36 1 555 0100",
                                       company_address: "1111 Budapest, Példa utca 1.", industry: "FMCG distribution",
                                       company_size: "50-249", erp_system: "SAP Business One")
  full.generate_api_token!
  demo = seed_user("demo@example.com", name: "Demo User", company: "Example Bt.")

  # ---- Full-tier user: company sales plan with hierarchy -----------------------
  plan = full.scenarios.create!(name: "Sales plan 2027", horizon: 12,
                                description: "Monthly turnover (kHUF) by product, Demo Kft.")
  load_csv(plan, full, "company_sales_hu.csv")
  names = { "BEV" => "Beverages", "DAIRY" => "Dairy", "SNACK" => "Snacks & sweets" }
  plan.product_groups.each { |group| group.update!(name: names.fetch(group.code, group.code)) }
  food = plan.product_groups.create!(code: "FOOD", name: "Food")
  plan.product_groups.where(code: %w[DAIRY SNACK]).find_each { |group| group.update!(parent: food) }
  khuf = Unit.find_by!(code: "kHUF")
  plan.products.update_all(unit_id: khuf.id)
  plan.products.find_by!(code: "P-900").update!(seasonality_setting: "seasonal")
  run = run_forecast(plan, full)

  # A manual correction with a trend break, as a planner would make it:
  # the energy drink is expected to flatten out from the 4th forecast month.
  energy = run.forecast_results.joins(:product).find_by!(products: { code: "P-120" })
  values = energy.forecast_values.to_a
  values[3].update!(is_break: true, user_value: (values[3].engine_value * 0.97).round(1))
  values[-1].update!(user_value: (values[3].engine_value * 0.99).round(1))
  # The protein bar has only 2 months of data: the plan is entered by hand.
  bar = run.forecast_results.joins(:product).find_by!(products: { code: "P-320" })
  bar.forecast_values.each_with_index { |v, i| v.update!(user_value: 1_250 + 40 * i) }

  # An archived earlier version of the plan
  previous = ScenarioCopier.new(plan, name: "Sales plan 2026 (closed)", with_data: true, with_hierarchy: true).call
  run_forecast(previous, full)
  previous.archive!

  # Algorithm benchmark: AirPassengers + synthetic series (forecast engine test set)
  if File.exist?(SAMPLES.join("benchmark_series.csv"))
    bench = full.scenarios.create!(name: "Algorithm benchmark", horizon: 12,
                                   description: "AirPassengers and the synthetic test series used in docs/forecast_engine.md")
    load_csv(bench, full, "benchmark_series.csv")
    load_csv(bench, full, "air_passengers.csv", mode: "append") if File.exist?(SAMPLES.join("air_passengers.csv"))
    run_forecast(bench, full)
  end

  # ---- Demo-tier user: one product, fully automatic ------------------------------
  first = demo.scenarios.create!(name: "My first forecast", horizon: 12)
  load_csv(first, demo, "single_product.csv")
  run_forecast(first, demo)

  # ---- Subscription: full@example.com has a paid annual subscription ---------------
  # Ordered and paid two months ago, recorded by the administrator (no e-mails).
  paid_on = Date.current - 60
  order = Subscription.order_for(full, "annual", today: paid_on)
  order.created_at = paid_on.in_time_zone.change(hour: 10)
  order.save!
  order.activate!(paid_on: paid_on, note: "Bank transfer (seed data)", recorded_by: User.find_by!(email: "admin@example.com"))
end

puts "Seeded: #{User.count} users, #{Scenario.count} plans, #{Product.count} products, #{ForecastRun.count} forecast runs."
puts "Sign in at http://localhost:3000 with admin@example.com, full@example.com or demo@example.com (password: #{PASSWORD})."
