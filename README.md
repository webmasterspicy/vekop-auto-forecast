# Auto-Forecast

A browser-based demand-side auto-forecast prototype for large companies and SMEs.
Users upload monthly turnover series. For each product the system fits several
statistical methods, picks the one that would have been most accurate on a hold-out
sample, and shows the forecast with an accuracy indicator. Plans can be organised into
product groups, corrected by hand or on a chart, reported and exported. ERP systems
connect through a JSON API.

The prototype implements the project **VEKOP-2.1.7-15 "Development of a cloud-based
auto-forecasting prototype product built on a data platform and data-mining tools"**
(Spicy Analytics Kft.). The grant application is the specification: every feature below
is traced back to its section.

![Graphical planner](docs/screenshots/09_planner_trend_break.png)

## Quick start

Requirements: Docker with Docker Compose. Nothing else needs to be installed.

```sh
docker compose up
```

The first start builds the image, creates the database and seeds demo data, which takes
a few minutes. Then:

- App: <http://localhost:3000>
- E-mails sent by the app (development mailbox): <http://localhost:3000/letter_opener>
- Background jobs (admins): <http://localhost:3000/admin/sidekiq>

| Demo account | Password | What it shows |
|---|---|---|
| `full@example.com` | `password123` | Full tier with an annual subscription: a 10-product sales plan with groups, seasonal settings, a trend-break correction, an archived plan to compare with, the algorithm benchmark plan, API token |
| `demo@example.com` | `password123` | Free demo tier: one product, fully automatic forecast |
| `admin@example.com` | `password123` | Administrator: user directory, subscriptions and payments, tiers and roles, master data |

These are local test values from `db/seeds.rb` (`SEED_PASSWORD` overrides the password).
To start again from clean demo data, run `docker compose exec web bin/rails db:seed:replant`.
Sample files to upload are in [`data/samples`](data/samples).

## Features and where they come from

| # | Requirement (application section) | Where in the app | Code |
|---|---|---|---|
| 1 | Browser-based web app; cloud database + cloud app server; production and staging (8.2 C) | Server-rendered Rails app; Heroku + AWS RDS configuration | `config/environments/{production,staging}.rb`, `Procfile`, `app.json`, [deployment](docs/deployment.md) |
| 2 | Quick registration, login, password sending and recovery, automatic e-mails (8.2 C) | Register, confirm e-mail, sign in, reset password; admin-created accounts get a set-password e-mail; welcome, pro-forma, payment, renewal, expiry, unlock and "forecast ready" e-mails | Devise, `AccountCreator`, `app/mailers` |
| 3 | Free "demo" (one series, fully automatic) and paid "full" tier (8.2 A–B) | Tier flag per user; limits enforced in policies and on upload | `ScenarioPolicy`, `SeriesValidator#check_tier_limit` |
| 4 | Common login and module shell; shared code for cross-module functions (8.2 C) | Dashboard with the Forecasting and Reporting modules | `layouts/application`, `DashboardController` |
| 5 | Admin: users, permissions, master data (8.2 C) | Admin → User directory, Units, Settings | `app/controllers/admin` |
| 6 | CSV upload with format and suitability validation (8.2 C) | Plan → Upload CSV → validation report → Load | `CsvImport`, `SeriesValidator`, `SeriesIngest` |
| 7 | Forecast horizon parameter (8.2 C) | Horizon on the plan and on each run (1–24 months) | `ForecastRunsController` |
| 8 | Length-based method rules, seasonality, automatic selection of the most accurate method (8.2 C–E) | Product page: chosen method and every candidate's hold-out score | `lib/forecast_engine` |
| 9 | Accuracy indicator with every forecast (8.2 C) | Traffic light + hold-out MAPE everywhere a forecast is shown | `AccuracyIndicator` |
| 10 | Product hierarchy with aggregated group forecasts (8.2 B–C) | Plan → Product groups (one level of nesting, manual assignment, bottom-up totals) | `ProductGroupsController`, `ScenarioPlan#aggregate` |
| 11 | Seasonal effects and basic forecast parameters per product or group, combined parameterisation (8.2 B–C) | Forecast settings: method (auto or fixed), seasonality, 12 user indices, "use history from"; products inherit from groups | `SeasonalitySettingsForm`, `ForecastEngine` `method:` |
| 12 | Manual correction: overwrite values, trend breaks with re-adjustment; plan manually (8.2 B–C) | Forecast table and chart on the product page; add products and edit actuals by hand | `PlanEditor`, `ForecastEngine::Adjustment`, `ObservationsController` |
| 13 | Graphical planner working both ways; user sets trend lines (8.2 B–C) | Drag points and trend lines (including the trend of the whole forecast); the table and chart stay in sync | `app/assets/javascripts/app/planner.js`, `PlanCalculator#lead_trend` |
| 14 | Plan archiving, new plan with/without data and hierarchy, reopen (8.2 C) | Archive, Reopen (read-only), "New plan from this one" | `ScenarioCopier` |
| 15 | KPI over an interval by product and group; top lists; summaries continuously visible (8.2 B–C) | Reporting module; plan summary on the plan page | `ReportBuilder`, `scenarios/_summary` |
| 16 | Exports: CSV, Excel, charts in several formats (8.2 B–C) | CSV (plan, report, raw, comparison), Excel (forecast table, report, comparison), PNG and PDF for every chart | `Exporters`, `charts.js` |
| 17 | API for ERP integration, with developer assistance (8.2 C, 10, 13 A) | `/api/v1` with per-user tokens; Swagger docs and interactive explorer; sample ERP script | `app/controllers/api`, [docs/api](docs/api) |
| 18 | Paid monthly subscription, freemium with monthly/quarterly/annual options (12, 13 C) | Pricing page, orders with a pro-forma invoice (bank transfer), admin records payments, reminders and expiry (no live card payments) | `SubscriptionOrder`, `PaymentRecorder`, `SubscriptionMaintenance` |
| 19 | Forecast "easy to interpret" (12) | "The forecast in plain words" on every product page | `ForecastNarrative` |
| 20 | Evaluating plans and scenarios (12) | Compare two plans by product, group and month | `PlanComparison` |
| 21 | Secure web interface (12) | Account lockout, sign-in and API rate limits, owner-only access | Devise `:lockable`, `rate_limit` |
| 22 | Project landing page publishing the results (8.4) | Public `/project` page with the algorithm test results computed live | `AlgorithmBenchmark` |
| 23 | Newsletter for registered users (13 C) | Opt-in at registration and on the profile; admin CSV export | `Admin::UsersController#newsletter_export` |

The [functional specification](docs/functional_specification.md) describes each module
in detail.

## Architecture

```
Browser (Bootstrap 3, jQuery, Chart.js 2)        ERP system
        │  server-rendered pages + JSON              │  /api/v1 (token)
        ▼                                            ▼
┌─────────────────────────── Rails 8.1 (Puma) ───────────────────────────┐
│ Devise + Pundit │ Forecasting │ Reporting & export │ Admin │ API      │
│                 └──────── services (app/services) ─────────┘          │
│                          lib/forecast_engine (plain Ruby)               │
└───────────────┬──────────────────────────────────────┬─────────────────┘
                │ Active Record                        │ Active Job
                ▼                                      ▼
          PostgreSQL                            Redis ──▶ Sidekiq worker
   (AWS RDS in production)                       (forecast runs, e-mails)
```

| Layer | Technology |
|---|---|
| App server | Puma; Heroku web and worker dynos in production (`Procfile`, `app.json`), Docker Compose locally |
| Framework | Ruby on Rails 8.1 with server-rendered ERB views, Ruby 3.4 |
| Database | PostgreSQL (17 locally, AWS RDS in production via `DATABASE_URL`) |
| Background jobs | Sidekiq on Redis 7.2: forecast runs and e-mails |
| Front end | Sprockets asset pipeline (Node.js as its JavaScript runtime), Bootstrap 3.4, jQuery, Chart.js 2.9 + chartjs-plugin-dragdata, jsPDF |
| Auth / roles | Devise (confirmable, recoverable), Pundit; the application's "Active Directory" is this user and role directory |
| E-mail | Action Mailer over SMTP; letter_opener_web in development |
| Exports | Ruby CSV, caxlsx |
| API | JSON REST under `/api/v1`, Swagger/OpenAPI 2.0 description |
| Forecast engine | Plain Ruby, no external statistics service ([docs/forecast_engine.md](docs/forecast_engine.md)) |

The architecture follows the application (Heroku, AWS, Ruby on Rails, Node.js, Redis).
The libraries are current supported versions, so the project builds and runs today.
Every component is free and open source.

## Forecast engine in brief

| Series length n | Candidate methods |
|---|---|
| n < 3 | none: manual planning |
| 3 ≤ n < 12 | simple exponential smoothing; Holt linear (n ≥ 6) |
| 12 ≤ n ≤ 24 | SES, Holt, linear trend on the 3-point moving average; × user seasonal indices if seasonal |
| n > 24 | SES, Holt, MA-trend; if seasonal also multiplicative decomposition (2×12 MA) and Holt-Winters multiplicative |

The last 3 / 6 / 12 points are held out, and every eligible method is scored by MAPE
(sMAPE when the series has zeros). The winner is refitted on the full series. The
indicator is green below 10%, amber up to 25% and red above. The specs check the engine
against hand-calculated examples and against Python statsmodels. A benchmark over
AirPassengers and 20 synthetic series forms the algorithm test report: see
[docs/forecast_engine.md](docs/forecast_engine.md).

## Tests

```sh
docker compose run --rm -e RAILS_ENV=test web bash -c "bin/rails db:prepare && bundle exec rspec"
```

- Engine unit specs and the statsmodels reference check: `spec/lib/forecast_engine`
- Model, service, mailer, request and API specs: `spec/models`, `spec/services`, `spec/mailers`, `spec/requests`
- To regenerate the reference fixture and the benchmark, see [docs/forecast_engine.md](docs/forecast_engine.md)

## Documentation

| Document | Contents |
|---|---|
| [docs/functional_specification.md](docs/functional_specification.md) | Modules and functions, with screenshots |
| [docs/user_guide.md](docs/user_guide.md) | Register → upload → forecast → adjust → report → export |
| [docs/forecast_engine.md](docs/forecast_engine.md) | Methods, selection, accuracy, corrections; algorithm test report |
| [docs/api/swagger.yaml](docs/api/swagger.yaml) | API description; [ERP integration example](docs/api/examples/erp_integration) |
| [docs/deployment.md](docs/deployment.md) | Heroku staging/production, AWS RDS, Redis, environment variables |

## Repository layout

```
app/                    Rails application (controllers, models, services, views, assets)
  services/             CSV import, forecast runner, plan calculator/editor, reports, exports
  assets/javascripts/   charts, graphical planner
config/                 configuration (development, test, staging, production)
db/                     migrations, schema, seeds
lib/forecast_engine/    forecast engine (plain Ruby)
spec/                   RSpec: engine, models, services, requests, API
docs/                   documentation, API description, screenshots
data/samples/           sample CSV datasets (demo, benchmark, validation example)
script/                 sample data generator, engine benchmark and reference check, screenshot capture
docker-compose.yml      local runtime: web, worker, postgres, redis
Procfile, app.json      Heroku deployment
```

## Development without Docker

With Ruby 3.4, PostgreSQL and Redis installed locally: `bundle install`,
`bin/rails db:prepare`, then `bin/rails server` and `bundle exec sidekiq` in a second
terminal. `DB_HOST`, `DB_USER`, `DB_PASSWORD` and `REDIS_URL` override the defaults
(localhost / postgres / postgres / redis://localhost:6379/0).

## Licence of components

All components are open source: Rails, Devise, Pundit, Kaminari, Puma, sidekiq-cron,
jQuery, Bootstrap, Chart.js, chartjs-plugin-dragdata, jsPDF and caxlsx under MIT;
Swagger UI (swagger-ui-dist) under Apache-2.0; PostgreSQL under the PostgreSQL licence;
Redis 7.2 under BSD-3-Clause; Sidekiq (open-source edition) under LGPL-3.0.
