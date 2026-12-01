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
> a fully automatic forecast. For several products, product groups, forecast settings,
> manual corrections and API access, subscribe to the **full** version (section 1.1).

### 1.1 Subscribe to the full version

1. Open **Pricing** in the menu. It compares the free demo with the full version and
   shows the monthly, quarterly and annual prices with the saving against paying
   monthly.
2. Click **Subscribe** for the period you want. If your company profile is not complete
   yet, you fill it in first; the pro-forma invoice is issued to your company.
3. Confirm the order. You get a **pro-forma invoice** by e-mail (it is also on **My
   profile**) with the amount, the bank details and a payment reference such as
   `AF-2026-000123`.
4. Transfer the amount and quote the reference. As soon as the payment arrives, the full
   version is switched on and you get an e-mail.

Seven days before your subscription ends you get a reminder; order again to renew. A
renewal starts the day after the current period ends. You can cancel an order until it
is paid. **My profile** shows your subscription and its history.

![Pricing](screenshots/29_pricing.png)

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

At the top, **The forecast in plain words** explains the forecast: the expected total
and its change against last year, which method was used and how accurate it was, the
seasonal peak and low, and what your corrections changed.

On the right, **Forecast method** shows the chosen method, its parameters and the
seasonality decision. Under **Why this method?** you see every method that was tried
and its error; the green row won.

The plan page also shows a **Plan summary**: the expected turnover for the forecast
months in total and by product group, compared with the same months a year earlier.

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

You can also set the trend of the whole forecast directly: select **Trend line** and
drag an end of the dashed line that runs through the plan. The months follow the new
line, and a trend break is added at the first forecast month.

![Planner with a trend break](screenshots/09_planner_trend_break.png)
![Seasonal product](screenshots/11_planner_seasonal.png)

**Reset all corrections** removes your values and breaks for the product. Corrections
are kept when you run the forecast again.

### 5.4 Manual planning: short series, new products, actuals

Series with fewer than 3 months have no automatic forecast. Type the plan month by
month in the table.

![Manual planning](screenshots/12_manual_planning.png)

- **New product without history**: on the plan page click **Add product** (above the
  products table), enter its code and name, and run the forecast. Its plan months
  appear empty, and you fill them in by hand.
- **Correct or add actuals**: on a product page click **Edit actuals**. Change a value,
  empty a field to remove that month, or add a month. Run the forecast again
  afterwards.

![Editing actuals](screenshots/25_edit_actuals.png)

### 5.5 Forecast settings (full version)

In **Forecast settings** on a product (or a group), choose:

- **Method**: *Auto* lets the system pick the most accurate method. You can also fix a
  method; the other methods are still scored so you can compare them. If the fixed
  method doesn't suit the series (for example Holt-Winters for a series without
  seasonality), the system uses the most accurate one and tells you why.
- **Seasonality**: *Auto* lets the system decide (it needs 24 months of data); or choose
  *Seasonal* or *Non-seasonal*.
- **Enter my own monthly indices**: 12 numbers, where 1.0 is an average month and 1.2
  is 20% above average.
- **Use history from**: a month. Older actuals are ignored, for example after a change
  in the product's listing.

Products set to *Auto* (or with no history month) follow their group's setting, and the
form shows what they inherit. Run the forecast again to apply the changes.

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

### Compare two plans

To compare scenarios, for example an optimistic and a cautious plan, or this year's
plan with last year's:

1. On a plan's report click **Compare with another plan…**, or on **Reporting** click
   **Compare plans** / **Compare…**.
2. Choose plan A and plan B (archived plans are listed too) and click **Compare**.
3. The interval starts as the months both plans forecast. Change it with the month
   fields and **Show**; **Default interval** resets it, and **Swap** exchanges A and B.

The table shows the total, each group and each product with the difference B − A and
in %. "Only in A/B" marks products or groups that are missing from the other plan.
**Excel** and **CSV** download the comparison, and the chart has **PNG** and **PDF**
buttons.

![Plan comparison](screenshots/26_plan_comparison.png)

## 7. Export

| What | Where |
|---|---|
| Forecast table (Excel) | Plan → **Export → Forecast table (Excel)** |
| Plan data (CSV) | Plan → **Export → Plan data (CSV)** |
| Raw data (CSV, re-uploadable) | Plan → **Export → Raw data (CSV)** |
| Report (CSV or Excel) | Report page → **Excel** / **CSV** |
| Plan comparison (CSV or Excel) | Comparison page → **Excel** / **CSV** |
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

**Try the API in your browser.** Open **API → Try the API in the explorer**, click
**Authorize** and enter `Token token=YOUR_API_TOKEN`. Open an endpoint, click **Try it
out**, fill in the parameters and click **Execute**. The requests work on your own
plans: `POST /series` loads data and `POST /forecasts` starts a run.

![API explorer](screenshots/27_api_explorer.png)

**About the project.** The **Project and results** link in the footer, also on the
landing page, describes the R&D project and shows the forecast engine's test results on
the benchmark series.

## 10. For administrators

**Admin** in the menu:

- **User directory**: find users, change tier (demo/full) and role, disable accounts or
  unlock accounts locked after too many failed sign-ins. **New user** creates an account
  for someone; they get an e-mail with a link to set their password. **Export
  newsletter list (CSV)** downloads the users who opted in to the newsletter.
- **Subscriptions**: orders waiting for payment are listed here and on the overview.
  When a transfer arrives, find the order by its payment reference and click **Record
  payment**: the user gets the full version and an e-mail. Orders and subscriptions can
  also be cancelled. Expired subscriptions are switched back to demo automatically every
  morning.
- **Units**: units of measure for products.
- **Settings**: default and maximum horizon, the demo product limit, the accuracy
  indicator limits, the fiscal year start and the currency; subscription prices, payment
  due days, the seller and bank details and the payment instructions printed on the
  pro-forma invoice. Fill in the bank details before taking orders.
- **Background jobs**: the Sidekiq queues and the daily subscription job.

![Admin users](screenshots/22_admin_users.png)
![Admin subscriptions](screenshots/31_admin_subscriptions.png)
