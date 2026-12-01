# Functional specification

This document describes the modules and functions of the Auto-Forecast prototype. It
follows the structure of the grant application (section 8.2 C): basic functions, the
Forecasting module with its forecast engine, the Reporting and export module, and the
API. Section references in brackets point to the application.

Contents

1. [Users and versions](#1-users-and-versions)
2. [Basic functions](#2-basic-functions)
3. [Forecasting module](#3-forecasting-module)
4. [Forecast engine](#4-forecast-engine)
5. [Reporting and export module](#5-reporting-and-export-module)
6. [API for ERP integration](#6-api-for-erp-integration)
7. [Data model](#7-data-model)
8. [Interpretations of the application](#8-interpretations-of-the-application)

---

## 1. Users and versions

| | Demo (free) | Full (monthly subscription) |
|---|---|---|
| Registration | e-mail and password, e-mail confirmation | the same, plus a detailed company profile |
| Products per plan | one product series | unlimited |
| Forecast | fully automatic (the engine decides everything) | automatic, plus seasonal settings per product or group |
| Product hierarchy, group forecasts | – | yes |
| Manual correction, trend breaks, graphical planner | – (view only) | yes |
| Reports and exports (CSV, Excel, PNG, PDF) | yes | yes |
| API access | – | yes |

A demo user requests the full version on the profile page, after completing the
company profile. The administrators receive the request by e-mail. An administrator
sets the account's tier to *full*. The prototype has no live payments, so this step
stands in for the subscription payment (13 C). The user is notified by e-mail.

Roles: **user** and **admin**. Administrators also have the admin area. Accounts can be
disabled, and disabled accounts cannot sign in.

## 2. Basic functions

### 2.1 Application server, database, environments (8.2 C)

- Browser-based web application with server-rendered pages. Ruby on Rails runs on the
  application server, which is Heroku in production. The central database is
  PostgreSQL on AWS RDS. Redis and Sidekiq run the forecast calculations in the
  background.
- Two identical environments, **staging** and **production**, in one Heroku pipeline.
  See [deployment.md](deployment.md).
- Locally, `docker compose up` runs the whole system: web, worker, PostgreSQL, Redis.

### 2.2 Module system and common login (8.2 C)

One login screen leads to a common shell. The navigation bar reaches the
**Forecasting** and **Reporting** modules, the **API** documentation, the profile and,
for administrators, the **Admin** area. Cross-module functions share one codebase:
authentication and permissions, charts and exports, and the read model of a plan
(`ScenarioPlan`).

![Dashboard](screenshots/03_dashboard.png)

### 2.3 Registration, login, e-mails (8.2 C)

| Function | Behaviour |
|---|---|
| Registration | Name, optional company, e-mail and password (8+ characters). A confirmation e-mail is sent; the account can sign in after confirming. |
| Login | E-mail and password, "remember me". |
| Password recovery | "Forgot your password?" sends a reset link valid for 6 hours. A notification is sent when the password changes. |
| Automatic e-mails | Confirmation, welcome (after confirmation), password reset and change, upgrade request received (to the user), upgrade request (to admins), tier changed, forecast ready / failed. |

E-mails are sent in the background. In development they are not delivered but can be
read at `/letter_opener`.

![Registration](screenshots/02_register.png)

### 2.4 Profile and upgrade

The profile shows the account and the detailed company profile: company, job title,
phone, address, tax number, industry, company size and ERP system. Fields marked * are
required for the full version. A demo user can request the full version once the
profile is complete. A full user generates or revokes the API token here.

![Profile and upgrade](screenshots/20_profile_upgrade.png)

### 2.5 Admin: users, permissions, master data (8.2 C)

| Screen | Functions |
|---|---|
| Overview | Number of users by tier, pending upgrade requests, active and archived plans, forecast runs in the last 30 days. |
| User directory | Search by name, e-mail or company; filter by tier, role and status; edit user details; change tier (demo/full) and role (user/admin); disable or enable an account. Admins cannot disable or demote themselves. |
| Units | Units of measure (master data) that can be assigned to products. |
| Settings | Default and maximum horizon, product series per plan on the demo tier, accuracy indicator limits, first month of the fiscal year, currency. |
| Background jobs | Sidekiq web UI with queues, running and failed jobs. |

The application's "Active Directory" is this user and role directory (see section 8).

![User directory](screenshots/22_admin_users.png)
![Settings](screenshots/23_admin_settings.png)

## 3. Forecasting module

The user carries out all planning work here. A **plan** is a named forecast scenario
with its own data, hierarchy, horizon and results. In the code it is called
`Scenario`.

![Plan overview](screenshots/07_plan_overview.png)

The plan page brings the steps together: (1) data, (2) forecast, (3) hierarchy. It also
shows a chart of all products and a table with each product's length category,
seasonality, chosen method, accuracy indicator and plan total. Products with manual
corrections are marked **M**.

### 3.1 Data loading and validation (8.2 C)

CSV files are uploaded in two steps: first **check**, then **load**.

Format: a header row, then one row per product and month.

| Column | Required | Format |
|---|---|---|
| `product_code` | yes | up to 40 characters |
| `product_name` | yes | text |
| `period` | yes | `YYYY-MM` (monthly data) |
| `value` | yes | number; decimal comma accepted in semicolon-separated files |
| `group_code` | no | assigns the product to a product group (created if needed) |

Encoding UTF-8 (a BOM is accepted). Separator comma or semicolon, detected
automatically or chosen by the user. Maximum 20 MB and 100,000 rows.

Checks:

| Check | Result |
|---|---|
| Encoding, empty file, missing headers, too many rows | the whole file is rejected |
| Empty fields, invalid month, non-numeric value, duplicate product/month | **error** – the row is skipped |
| Different names for the same product code | warning – the first name is used |
| Gaps (missing months inside a series) | warning – filled by linear interpolation when loading, marked as interpolated |
| Negative values | warning – kept |
| Series shorter than 3 months | warning – no automatic forecast, manual planning |
| Demo tier: more than one product series in the plan | the whole file is rejected |
| Unknown extra columns | warning – ignored |

The report lists every error and warning with its row number. For each series it shows
the period covered, the number of months, gaps, negatives and the **length category**:
< 3, 3–11, 12–24 or > 24.

Loading modes:

- **Append**: new products and months are added; months already loaded are overwritten.
- **Replace**: the plan's data is replaced by the file.

![Upload report](screenshots/06_upload_report.png)

### 3.2 Forecast parameteriser (8.2 C)

The **horizon** is the number of months to forecast: default 12, maximum 24 (both are
admin settings). It is set on the plan and confirmed when a run is started. A forecast
starts the month after each product's last actual.

### 3.3 Running the forecast

"Run forecast" queues a **forecast run** as a background job, so large plans never
block the interface. The run page shows the progress and returns to the plan when the
run finishes. An e-mail is also sent. Only one run per plan can be in progress at a
time. When a plan is re-run, the user's manual corrections are carried over to the new
results by month.

### 3.4 Product hierarchy builder (8.2 C) – full version

- Groups have a code and a name. A group may belong to a top-level group (one level of
  nesting).
- Products are assigned by hand in one table, from the `group_code` column of the
  upload, or on the product page.
- **Group forecast = sum of the member products' plans** (bottom-up), including the
  products of sub-groups. The group page shows the aggregated chart and monthly table.

![Hierarchy](screenshots/13_hierarchy.png)
![Group forecast](screenshots/14_group_forecast.png)

### 3.5 Seasonal effects (8.2 C) – full version

For every product and group:

- **Auto**: the engine tests for seasonality when there are at least 24 months.
- **Seasonal** / **Non-seasonal**: the user decides.
- Optionally **12 monthly indices** entered by the user. They are normalised to average
  1 and override the computed ones.

A product set to *Auto* inherits its group's setting, and the group inherits from its
parent. User indices are inherited the same way. Settings take effect at the next
forecast run. Demo forecasts are always fully automatic.

### 3.6 Results, calculation and manual correction (8.2 C) – correction in the full version

The product page shows:

- **Accuracy indicator**: traffic light and the hold-out error of the chosen method.
- **Method and parameters** (e.g. α, β, γ), series length and category, the
  seasonality decision with its source and test statistics, and the hold-out length.
- **"Why this method?"**: every candidate method with its hold-out score; the winner
  is highlighted.
- **Forecast table**: engine forecast, the user's value, trend break, trend and the
  resulting **plan** value per month.

Corrections:

- **Overwrite** a month: the user's value replaces the forecast in that month only.
- **Trend break** at a month *t*: the forecast before *t* is kept. From *t*, a new trend
  line is fitted through the user's values in the segment, keeping the seasonal
  indices, and every later month is recalculated. With one value, the line keeps the
  forecast's slope; with two or more, it is a least-squares fit.
- **Reset**: removes every correction of the product.

![Planner with a trend break](screenshots/09_planner_trend_break.png)

### 3.7 Graphical planning interface (8.2 B–C) – full version

The chart shows the **actuals**, the **engine forecast** (dashed), the **plan** and, for
every trend break, its **trend line** with a vertical marker. It works both ways:

| Mode | On the chart | Effect |
|---|---|---|
| Move points | drag a plan point | that month's value is overwritten (in a break segment the line is re-fitted) |
| Trend break | click a forecast month | sets or removes a break there |
| Trend line | drag either end of a break's trend line | the segment's values are derived from the line |
| (table) | type a value or tick "trend break" | the chart is redrawn |

Every change is saved immediately and recalculated on the server, then the chart and
table are redrawn from the result.

![Trend line mode](screenshots/10_planner_trend_line_mode.png)
![Seasonal product](screenshots/11_planner_seasonal.png)

Series shorter than 3 months have no engine forecast. The user enters the plan in the
table (or uses trend breaks).

![Manual planning](screenshots/12_manual_planning.png)

### 3.8 Plan archiving (8.2 C)

- **Archive**: the plan becomes read-only. It keeps its data, results and corrections.
- **Reopen**: archived plans can be opened, viewed, reported and exported at any time.
- **New plan from this one**: copies the plan, optionally keeping the **base data**
  (products and actuals) and/or the **hierarchy** (groups, assignments, seasonal
  settings), and optionally archives the source. Forecast results are not copied.
- **New plan**: an empty plan without data or hierarchy.

![New plan from an existing one](screenshots/17_copy_plan.png)

## 4. Forecast engine

The engine (`lib/forecast_engine`) implements the trend-fitting approach described in
the application:

| Length (n) | Candidate methods |
|---|---|
| n < 3 | none: manual planning |
| 3 ≤ n < 12 | exponential smoothing (SES); Holt linear from n ≥ 6 |
| 12 ≤ n ≤ 24 | SES, Holt, linear trend on the 3-point moving average (MA-trend); MA-trend × seasonal indices if seasonal |
| n > 24 | SES, Holt, MA-trend; if seasonal: multiplicative decomposition with the 2×12 centred moving average, Holt-Winters multiplicative |

**Seasonality.** A 3-point moving average is used for non-seasonal series and a
12-point (2×12 centred) one for seasonal series, with a multiplicative model.
Auto-detection runs from n ≥ 24: the series is seasonal if the lag-12 autocorrelation of
the detrended series is above 0.3 and the seasonal indices vary by more than ±5%.

**Automatic selection.** The last *h* months are held out (h = 3 / 6 / 12 by length
category). Every eligible method is fitted on the rest and scored by MAPE, or sMAPE when
the series contains zeros. The best one is refitted on the whole series. Every
candidate's score is stored.

**Accuracy indicator.** The winner's hold-out error: green < 10%, amber 10–25%,
red > 25%. The limits are admin settings.

Method details, the decisions taken where the application is open, and the algorithm
test report are in [forecast_engine.md](forecast_engine.md).

## 5. Reporting and export module

![Report](screenshots/15_report.png)

### 5.1 KPI calculation (8.2 C)

For a plan and a selectable interval (default: the forecast horizon), the report shows
the **expected aggregate turnover**:

- in **total**, by **product group** (including parent groups) and by **product**;
- compared with the **same interval a year earlier**, with the change in %.

Each month uses the actual value where there is one, and the plan otherwise (the
forecast including corrections). The change is like-for-like: it only counts products
that have data for every month of the earlier interval. The chart shows the monthly
total for the previous 12 months and the interval.

### 5.2 Top lists (8.2 C)

Top 10 **rising** and **falling** products (change vs the previous year), top products
**by volume**, and the products with the **worst forecast accuracy**.

### 5.3 Exports (8.2 B–C)

| Export | Format | Contents |
|---|---|---|
| Forecast table | Excel (.xlsx) | Plan values by product and month with group subtotals and the total; methods sheet (method, parameters, accuracy, candidates); actuals sheet |
| Plan data | CSV | Actuals and forecast rows per product and month: engine value, user value, plan value, trend break, method, accuracy |
| Raw data | CSV | The plan's actuals in the upload format, so they can be edited and uploaded again |
| Report | CSV, Excel | KPI table and top lists for the selected interval |
| Charts | PNG, PDF | Every chart (plan, product, group, report) has PNG and PDF buttons |

## 6. API for ERP integration

A JSON REST API under `/api/v1` lets ERP systems push data and read forecasts (8.2 C,
milestone 10). It is available to full users with a personal token
(`Authorization: Token token=…`).

| Method & path | Purpose |
|---|---|
| `GET /plans` | List plans |
| `POST /series` | Upload or append rows (same fields and validation as the CSV); `plan_name` creates a plan |
| `POST /forecasts` | Start a run (horizon, optional product codes); returns the run id |
| `GET /forecasts/:id` | Status; when finished, method, accuracy, candidates and forecast per product |
| `GET /plans/:id/export(.csv)` | Plan data as JSON or CSV |
| `GET /products`, `GET /groups` | Master data and hierarchy |

Full description: [api/swagger.yaml](api/swagger.yaml) (OpenAPI 2.0, also served at
`/api/v1/swagger`). The sample integration script is in
[api/examples/erp_integration](api/examples/erp_integration).

![API documentation page](screenshots/16_api_docs.png)

## 7. Data model

| Table | Purpose / key fields |
|---|---|
| `users` | e-mail, encrypted password, name, company and profile, tier (demo/full), role (user/admin), disabled, api_token |
| `scenarios` | plans: user, name, horizon, status (active/archived), copied_from |
| `product_groups` | scenario, code, name, parent, seasonality setting |
| `products` | scenario, group, unit, code, name, seasonality setting |
| `observations` | product, period (month start), value, interpolated flag |
| `seasonal_indices` | product or group, month 1–12, index, source (user/computed) |
| `uploads` | scenario, file name, separator, mode, rows ok/failed, error report, series summary |
| `forecast_runs` | scenario, status, horizon, progress, job id, times, error |
| `forecast_results` | run, product, method, parameters, accuracy and metric, length category, seasonality decision, candidate scores |
| `forecast_values` | result, period, engine value, user value, trend break |
| `units`, `app_settings` | master data |

## 8. Interpretations of the application

| In the application | Implemented as |
|---|---|
| "Active Directory" in a Rails/Heroku stack | The user and role directory inside the application (Devise and roles). It is not Microsoft AD. |
| "Rails server configuration" while the app server is Heroku | The Rails application configuration and its deployment on Heroku. |
| The Reporting module described with the same words as the Forecasting module | The detailed Reporting description is followed: KPIs, top lists, exports. |
| XLS export (demo) and CSV export (Reporting) | Both: Excel for tables, CSV for raw and plan data. |
| Forecasts for food, pharma, fuel, electricity, gas, cash | Generic monthly time series; no domain-specific logic. |
| Paid monthly subscription | A tier flag set by an administrator; no live payments. |
| The 3 / 12 / 24 point rules | The prototype works on monthly periods. |
