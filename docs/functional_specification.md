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

| | Demo (free) | Full (monthly, quarterly or annual subscription) |
|---|---|---|
| Registration | e-mail and password, e-mail confirmation | the same, plus a detailed company profile |
| Products per plan | one product series | unlimited |
| Forecast | fully automatic (the engine decides everything) | automatic, plus forecast settings (method, seasonality, history) per product or group |
| Product hierarchy, group forecasts | – | yes |
| Manual correction, trend breaks, graphical planner | – (view only) | yes |
| Reports, plan comparison and exports (CSV, Excel, PNG, PDF) | yes | yes |
| API access | – | yes |

The full version is a paid subscription (section 2.4). Roles: **user** and **admin**.
Administrators also have the admin area. Accounts can be disabled, and disabled
accounts cannot sign in.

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
| Password sending | An administrator can create an account (section 2.5). The user receives a "Your account has been created" e-mail with a link to set their own password, valid for 6 hours; after that, "Forgot your password?" sends a new one. |
| Newsletter | Registration and the profile form have a newsletter opt-in checkbox. The time of the opt-in is stored and cleared on opt-out. |
| Automatic e-mails | Confirmation, welcome (after confirmation), password reset and change, account created (password setup), account unlock, pro-forma invoice, payment received, renewal reminder, subscription expired or cancelled, new order (to admins), tier changed, forecast ready / failed. |

E-mails are sent in the background. In development they are not delivered but can be
read at `/letter_opener`.

![Registration](screenshots/02_register.png)

### 2.4 Profile, pricing and subscription (8.2 B, 13 C)

The profile shows the account and the detailed company profile: company, job title,
phone, address, tax number, industry, company size and ERP system. Fields marked * are
required for the full version. A full user generates or revokes the API token here. The
profile also shows the subscription and its history.

**Pricing.** The full version is a subscription with monthly (1 month), quarterly (3
months) and annual (12 months) periods, the freemium model of the business plan. Prices
and their currency are admin master data (Admin → Settings → Subscription and payment;
defaults 9 900 / 26 900 / 99 000 HUF). The public **Pricing** page (navigation bar and
landing page) compares the free Demo with the Full version. It shows each period's
price, its monthly equivalent and the saving against the monthly price, plus a feature
table.

**Ordering.** There are no live card payments: payment is by bank transfer against a
pro-forma invoice. A signed-in user with a complete company profile chooses a period and
confirms the order. Users without a complete profile are sent to the profile form first
and then return to their order. The order waits for payment with a unique payment
reference (AF-<year>-<6 digits>). The user receives a pro-forma invoice by e-mail with
the amount, period, reference, due date, seller and bank details and payment
instructions, and the administrators are notified. A user can cancel an order until it
is paid. Only one order can wait for payment at a time. An order placed during an
active subscription is a renewal: it starts the day after the current period ends, or
on the payment date if that is later. There is no automatic renewal. The data model
(`payment_method`, `PaymentRecorder`) lets a payment gateway be added later.

**Payment and expiry.** An administrator records the payment (section 2.5), which
activates the subscription and sets the account to *full*. A daily job (sidekiq-cron,
`config/schedule.yml`, 06:15 Budapest time; on Heroku Scheduler
`bin/rails subscriptions:maintain`) e-mails a renewal reminder 7 days before a
subscription ends. After the last day it marks the subscription expired and moves the
user back to demo, with an e-mail, unless another paid subscription covers today.
Accounts an administrator set to *full* by hand without a subscription are never changed
by the job.

![Pricing](screenshots/29_pricing.png)
![Pro-forma invoice](screenshots/30_pro_forma.png)
![Profile with subscription](screenshots/20_profile_upgrade.png)

### 2.5 Admin: users, permissions, master data (8.2 C)

| Screen | Functions |
|---|---|
| Overview | Number of users by tier, orders waiting for payment, active and archived plans, forecast runs in the last 30 days. |
| User directory | Search by name, e-mail or company; filter by tier, role, status (disabled, locked, waiting for payment) and newsletter; create a user (the user is e-mailed a link to set the password); edit user details; change tier (demo/full) and role (user/admin) by hand; disable or enable an account; unlock a locked account; subscription history; "Export newsletter list (CSV)" with the confirmed, enabled subscribers. Admins cannot disable or demote themselves. |
| Subscriptions | Orders by status, searchable by payment reference, e-mail, name or company; a warning while the bank account is not set. "Record payment" (date, note) activates an order: it starts on the payment date, or the day after the user's current paid period ends; the tier becomes full and the user is e-mailed. An order, or a paid subscription, can be cancelled; for a paid one the user returns to demo unless another paid subscription covers today. |
| Units | Units of measure (master data) that can be assigned to products. |
| Settings | Default and maximum horizon, product series per plan on the demo tier, accuracy indicator limits, first month of the fiscal year, currency; subscription prices and currency, payment due days, seller and bank details, payment instructions. |
| Background jobs | Sidekiq web UI with queues, running and failed jobs, and the recurring jobs (Cron tab). |

The application's "Active Directory" is this user and role directory (see section 8).

![User directory](screenshots/22_admin_users.png)
![Subscriptions](screenshots/31_admin_subscriptions.png)
![Settings](screenshots/23_admin_settings.png)

### 2.6 Security (12)

The application has to be "accessible through a web interface and secure":

- HTTPS only in production; passwords stored with bcrypt; e-mail confirmation before
  the first sign-in; disabled accounts cannot sign in.
- **Account lockout:** an account locks after 10 failed sign-ins, and the 9th failure
  shows a last-attempt warning. The user gets an unlock link by e-mail ("Didn't receive
  unlock instructions?" resends it), and the account unlocks by itself after one hour.
  Administrators see locked accounts and can unlock them.
- **Rate limits:** sign-in is limited to 10 attempts per IP address in 3 minutes (HTTP
  429 with a message on the sign-in form). The API is limited to 300 requests per minute
  per token, or per IP address without a token: HTTP 429 with a JSON `error` and
  `Retry-After: 60`.
- Every plan is reachable only by its owner (Pundit policies); API tokens are per user
  and can be revoked.

### 2.7 Public project and results page (8.4)

"We will also create a landing page for the project on which we will publish the
results." `/project` needs no login and is linked from the landing page and the footer.
It shows:

- the project title, the number VEKOP-2.1.7-15 and the beneficiary, Spicy Analytics Kft.;
- the aim, and the result: the prototype and its modules;
- the forecasting approach: length categories and candidate methods, seasonality,
  automatic selection and the accuracy indicator;
- the algorithm test results, computed live by the forecast engine from
  `data/samples/air_passengers.csv` and `benchmark_series.csv` (horizon 12, automatic
  seasonality). Per series it shows n, category, seasonality, hold-out, each candidate's
  score, the selected method and its accuracy, plus a summary and the selected methods
  by length category. The result is cached and recalculated when the data or the engine
  changes.

![Project and results](screenshots/28_project_page.png)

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

### 3.5 Forecast settings: seasonal effects and basic parameters (8.2 B–C) – full version

The application asks for "the basic parameters that influence the forecast, with
per-product and combined parameterisation (e.g. setting seasonal effects for a product
group)". Every product and every group has **forecast settings**:

| Setting | Values | Effect |
|---|---|---|
| Method | Auto (most accurate) or one of the six methods | Auto: the engine picks the method with the smallest hold-out error. A fixed method is used when the length rules allow it for the series; all methods are still scored so the user can compare. If the fixed method cannot be used (e.g. Holt-Winters for a non-seasonal series), the engine falls back to automatic selection and says why. |
| Seasonality | Auto / Seasonal / Non-seasonal | Auto: the engine tests for seasonality when there are at least 24 months. |
| Monthly indices | optional, 12 numbers | Entered by the user, normalised to average 1, override the computed ones (needs "Seasonal"). |
| Use history from | a month, or empty | Actuals before this month are ignored, e.g. after a listing change or a structural break. |

Combined parameterisation: a product set to *Auto* (or with an empty history start)
inherits its group's setting, and a group inherits from its parent. User indices are
inherited the same way. The forms show which values are inherited. Settings take effect
at the next forecast run. Demo forecasts are always fully automatic.

### 3.6 Results, calculation and manual correction (8.2 C) – correction in the full version

The product page shows:

- **The forecast in plain words**: a short explanation for users without statistical
  training: the expected total for the horizon and the change against the same months a
  year earlier, which method was used and why (or that it was fixed in the settings),
  how accurate it was on the hold-out months, the seasonal peak and low month, the
  monthly range, the effect of the user's corrections and trend breaks, and any ignored
  history.
- **Accuracy indicator**: traffic light and the hold-out error of the chosen method.
- **Method and parameters** (e.g. α, β, γ), whether the method was chosen automatically,
  set by the user or a fallback, series length and category, the history used, the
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

The chart shows the **actuals**, the **engine forecast** (dashed), the **plan**, the
**trend line** of the plan (the whole horizon, or up to the first trend break) and, for
every trend break, the trend line of its segment with a vertical marker. The
application asks that "the user can set the trend lines for individual products
manually, and the product automatically adjusts the forecast figures accordingly", and
the reverse. It works both ways:

| Mode | On the chart | Effect |
|---|---|---|
| Move points | drag a plan point | that month's value is overwritten (in a break segment the line is re-fitted and redrawn) |
| Trend break | click a forecast month | sets or removes a break there |
| Trend line | drag either end of a trend line | the months the line covers are recalculated from it (seasonal indices kept); moving the plan's own trend line adds a break at its first month |
| (table) | type a value or tick "trend break" | the chart is redrawn |

Every change is saved immediately and recalculated on the server, then the chart and
table are redrawn from the result.

![Trend line mode](screenshots/10_planner_trend_line_mode.png)
![Seasonal product](screenshots/11_planner_seasonal.png)

Series shorter than 3 months have no engine forecast. The user enters the plan in the
table (or uses trend breaks).

![Manual planning](screenshots/12_manual_planning.png)

### 3.8 Manual planning: products and actuals by hand (8.2 C)

"Through the interface the user can also plan manually":

- **Add product** (plan page): code, name, group and unit, without any upload, e.g. for
  a new product without history. The demo version keeps its one-product limit.
- **Edit actuals** (product page): the monthly actuals in a table. Change a value, empty
  a field to remove the month, or add a month. Gaps inside the series are filled by
  linear interpolation, as with uploads. Changes take effect at the next forecast run.
- A product with fewer than 3 months of actuals gets empty plan months at the next run,
  and the user enters its plan in the table or on the chart.

![Editing actuals](screenshots/25_edit_actuals.png)

### 3.9 Plan summary (8.2 B)

"Simple summaries and report information on the plan as a whole are continuously
visible": once a plan has a forecast, the plan page shows a **plan summary**. It gives
the expected turnover for the forecast horizon in total and by product group, next to
the same months a year earlier, with the change. A link leads to the full report.

### 3.10 Plan archiving (8.2 C)

- **Archive**: the plan becomes read-only. It keeps its data, results and corrections.
- **Reopen**: archived plans can be opened, viewed, reported and exported at any time.
- **New plan from this one**: copies the plan, optionally keeping the **base data**
  (products and actuals) and/or the **hierarchy** (groups, assignments, forecast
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
| Plan comparison | CSV, Excel | Plan A vs plan B by product, group and in total, with difference and difference %; monthly totals |
| Charts | PNG, PDF | Every chart (plan, product, group, report, comparison) has PNG and PDF buttons |

### 5.4 Plan comparison (scenarios)

The application expects planners to spend their time "evaluating the plan, scenarios
and fine-tuning". Two plans of the same user, active or archived, are compared over one
month interval. The comparison opens from a plan's report ("Compare with another
plan…") or from the Reporting list ("Compare plans" / "Compare…").

By default the interval is the months both plans forecast. Without a common month it
falls back to plan A's forecast months, then plan B's, then the months after plan A's
last actual. The user can choose any interval.

The page shows the expected turnover of plan A and plan B in total, by product group
(matched by group code) and by product (matched by product code), with the difference
B − A and the difference as a % of plan A. Products and groups in only one plan are
listed and marked "only in A" or "only in B". They count as zero in the other plan, and
no % is calculated for them. Each month uses the actual where there is one and the plan
otherwise, the same rule as the KPI report. A chart shows both plans' monthly totals.
Only the signed-in user's own plans can be compared.

![Plan comparison](screenshots/26_plan_comparison.png)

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

**API explorer ("developer assistance", 13 A).** The interactive explorer
(`/api-docs/explorer`, linked from the API documentation page) shows `/api/v1/swagger`
in Swagger UI 5.32.15, vendored under `public/vendor/swagger-ui`. A developer clicks
**Authorize**, enters `Token token=…`, and can call every endpoint from the browser
against their own plans. Requests go to the same server, with no external validator.

![API explorer](screenshots/27_api_explorer.png)

The forecast results in the API also report `method_source` and `method_note` (automatic,
fixed by the user, or fallback), and products report their `method_setting` and
`history_start`.

## 7. Data model

| Table | Purpose / key fields |
|---|---|
| `users` | e-mail, encrypted password, name, company and profile, tier (demo/full), role (user/admin), disabled, lockout (failed attempts, locked at), newsletter opt-in, api_token |
| `scenarios` | plans: user, name, horizon, status (active/archived), copied_from |
| `product_groups` | scenario, code, name, parent, seasonality setting, method setting, history start |
| `products` | scenario, group, unit, code, name, seasonality setting, method setting, history start |
| `observations` | product, period (month start), value, interpolated flag |
| `seasonal_indices` | product or group, month 1–12, index, source (user/computed) |
| `uploads` | scenario, file name, separator, mode, rows ok/failed, error report, series summary |
| `forecast_runs` | scenario, status, horizon, progress, job id, times, error |
| `forecast_results` | run, product, method and its source (auto/user/fallback), parameters, accuracy and metric, length category, history start used, seasonality decision, candidate scores |
| `forecast_values` | result, period, engine value, user value, trend break |
| `subscriptions` | user, billing period, amount and currency, payment reference, status (pending payment / active / expired / cancelled), payment method, ordered, due, paid, start and end dates |
| `units`, `app_settings` | master data |

## 8. Interpretations of the application

| In the application | Implemented as |
|---|---|
| "Active Directory" in a Rails/Heroku stack | The user and role directory inside the application (Devise and roles). It is not Microsoft AD. |
| "Rails server configuration" while the app server is Heroku | The Rails application configuration and its deployment on Heroku. |
| The Reporting module described with the same words as the Forecasting module | The detailed Reporting description is followed: KPIs, top lists, exports. |
| XLS export (demo) and CSV export (Reporting) | Both: Excel for tables, CSV for raw and plan data. |
| Forecasts for food, pharma, fuel, electricity, gas, cash | Generic monthly time series; no domain-specific logic. |
| Paid monthly subscription; freemium with monthly, quarterly and annual options | Subscriptions for 1, 3 or 12 months, paid by bank transfer against a pro-forma invoice and recorded by an administrator; no live card payments. An administrator can still set the tier by hand. |
| The 3 / 12 / 24 point rules | The prototype works on monthly periods. |
