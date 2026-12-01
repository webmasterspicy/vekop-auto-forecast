# User guide

This guide follows one planning cycle: **register → upload → forecast → adjust →
report → export**. The screenshots come from the local demo
(`docker compose up`; demo accounts in the README).

## 1. Register and sign in

1. Open the application and click **Try the free demo** (or **Register**).
2. Enter your name, company (optional), e-mail address and a password of at least 8
   characters.
3. You receive an e-mail with a confirmation link. Click it, then sign in. A welcome
   e-mail follows.

Forgot your password? Click **Forgot your password?** on the sign-in page to get a
reset link by e-mail.

![Landing page](screenshots/01_landing.png)

After signing in you see the **dashboard**: the Forecasting and Reporting modules, your
recent plans and forecast runs.

![Dashboard](screenshots/03_dashboard.png)

> **Demo or full?** A new account is a free **demo** account: one product per plan, with
> a fully automatic forecast. For several products, product groups, seasonal settings,
> manual corrections and API access, complete your company profile and click **Request
> the full version** on **My profile**. The full version is a monthly subscription.
> Once it is arranged, we switch your account and you get an e-mail.

## 2. Create a plan

A **plan** is a named forecast, e.g. "Sales plan 2027". Go to **Forecasting → New
plan**, give it a name and a **horizon**: how many months ahead to forecast (default 12,
at most 24).

![Plans](screenshots/04_plans.png)

## 3. Upload your data

Prepare a CSV file with one row per product and month:

```
product_code,product_name,period,value,group_code
P-100,Mineral water 1.5l,2015-01,12450,BEV
P-100,Mineral water 1.5l,2015-02,11870,BEV
```

- `period` is the month as `YYYY-MM`.
- `value` is the month's turnover (or quantity).
- `group_code` is optional (full version: it puts the product into a product group).
- Excel: use **Save as → CSV UTF-8**. Semicolon-separated files with a decimal comma
  (`8020,5`) are fine.

On the plan, click **Upload CSV**, choose the file and click **Check file**. Choose
**Append** to add to existing data, or **Replace** to start over.

![Upload form](screenshots/05_upload_form.png)

Nothing is loaded yet. You first see the **upload report**:

- **Errors** (red), such as an invalid month, a value that is not a number, or a
  duplicate month. These rows will be skipped.
- **Warnings** (yellow), such as gaps (filled by interpolation), negative values, or
  series too short for an automatic forecast.
- Each series with its period, number of months and **length category**.

If the report looks right, click **Load**. Otherwise fix the file and upload it again.

![Upload report](screenshots/06_upload_report.png)

The example above uses `data/samples/invalid_example.csv`, a file with typical
mistakes.

## 4. Run the forecast

On the plan page, check the horizon in box **2. Forecast** and click **Run forecast**.
The calculation runs in the background. You can watch the progress or leave the page;
an e-mail tells you when it is ready.

For every product the system:

1. looks at how long the series is (< 3, 3–11, 12–24 or more than 24 months);
2. decides whether the series is seasonal (automatically from 24 months, or as you set
   it);
3. tries every suitable method on the past, holding back the last 3, 6 or 12 months;
4. picks the method that would have predicted those months best and forecasts with it.

![Plan overview](screenshots/07_plan_overview.png)

The **Accuracy** column is the forecast's traffic light:

| | Hold-out error | Meaning |
|---|---|---|
| green | below 10% | reliable |
| amber | 10–25% | use with care |
| red | above 25% | the series is hard to forecast; consider corrections |

Products with fewer than 3 months show **manual planning**: enter their plan yourself
(section 5.4).

## 5. Review and adjust

Click a product code (or **Planner**) to open the product page.

On the right, **Forecast method** shows the chosen method, its parameters and the
seasonality decision. Under **Why this method?** you see every method that was tried
and its error; the green row won.

### 5.1 Overwrite values (full version)

Type a value in **Your value** in the forecast table and press Enter. The plan for that
month changes, and the chart follows. Clear the field to go back to the forecast.

### 5.2 Drag on the chart (full version)

With **Move points** selected, drag a red plan point up or down. The table follows.

### 5.3 Trend breaks (full version)

If you expect the trend to change from a certain month (a new competitor, a price
change, a listing), tick **Trend break** in that month's row, or select **Trend break**
and click the month on the chart. From that month on:

- enter one or more values in the segment, and the trend line is re-fitted through them
  while the monthly seasonal pattern is kept; or
- select **Trend line** and drag either end of the dashed line, and the months of the
  segment are recalculated from the line.

![Planner with a trend break](screenshots/09_planner_trend_break.png)
![Seasonal product](screenshots/11_planner_seasonal.png)

**Reset all corrections** removes your values and breaks for the product. Corrections
are kept when you run the forecast again.

### 5.4 Manual planning for short series

Series with fewer than 3 months have no automatic forecast. Type the plan month by
month in the table.

![Manual planning](screenshots/12_manual_planning.png)

### 5.5 Seasonal effects (full version)

In **Seasonal effects** on a product (or a group), choose:

- **Auto**: the system decides (it needs 24 months of data);
- **Seasonal** or **Non-seasonal**: you decide;
- **Enter my own monthly indices**: 12 numbers, where 1.0 is an average month and 1.2
  is 20% above average.

Products set to *Auto* follow their group's setting. Run the forecast again to apply
the changes.

### 5.6 Product groups (full version)

On the plan page click **Product groups**. Create groups, optionally inside a top-level
group, and assign products in the table. Each group page shows the **group forecast**,
the sum of its products' plans.

![Product groups](screenshots/13_hierarchy.png)
![Group forecast](screenshots/14_group_forecast.png)

## 6. Report

Click **Report** on the plan, or open **Reporting** and choose a plan. Choose the
interval (by default, the forecast months) and click **Show**.

- **Expected turnover** in total, by group and by product, compared with the same
  months a year earlier.
- **Top lists**: rising and falling products, the largest products and the products
  with the least accurate forecasts.

![Report](screenshots/15_report.png)

## 7. Export

| What | Where |
|---|---|
| Forecast table (Excel) | Plan → **Export → Forecast table (Excel)** |
| Plan data (CSV) | Plan → **Export → Plan data (CSV)** |
| Raw data (CSV, re-uploadable) | Plan → **Export → Raw data (CSV)** |
| Report (CSV or Excel) | Report page → **Excel** / **CSV** |
| Any chart (PNG or PDF) | the **PNG** / **PDF** buttons above the chart |

## 8. Archive and start a new plan

When a planning round is finished:

- **Plan → Archive** makes the plan read-only. Archived plans are listed under
  **Forecasting** and can be reopened, reported and exported at any time.
- **Plan → New plan from this one…** starts the next round. Choose whether to keep the
  base data and the product groups, and whether to archive the current plan.
- **New plan** starts an empty plan.

![New plan from an existing one](screenshots/17_copy_plan.png)

## 9. Connect your ERP system (full version)

On **My profile → API access**, generate an API token. Your IT team can then push
monthly sales to the system and read forecasts back automatically. See **API** in the
menu, and the example script in `docs/api/examples/erp_integration`.

![API](screenshots/16_api_docs.png)

## 10. For administrators

**Admin** in the menu:

- **User directory**: find users, change tier (demo/full) and role, or disable
  accounts. Upgrade requests are listed on the overview.
- **Units**: units of measure for products.
- **Settings**: default and maximum horizon, the demo product limit, the accuracy
  indicator limits, the fiscal year start and the currency.
- **Background jobs**: the Sidekiq queues.

![Admin users](screenshots/22_admin_users.png)
