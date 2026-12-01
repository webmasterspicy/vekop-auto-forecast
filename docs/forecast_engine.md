# Forecast engine

This document describes the forecast engine of the VEKOP Auto-Forecast prototype and contains the algorithm test report required by section 6.7 of the developer brief. The engine implements section 6 of the brief: length-based method rules, seasonality handling, automatic selection of the most accurate method, the accuracy indicator, and manual corrections with trend breaks.

The engine is plain Ruby with no dependencies outside the standard library. It lives in `lib/forecast_engine/` and has no knowledge of Rails. The Rails application calls it from a Sidekiq job and stores the result.

## Contents

1. [Usage](#1-usage)
2. [Conventions](#2-conventions)
3. [Eligibility by series length](#3-eligibility-by-series-length)
4. [Seasonality](#4-seasonality)
5. [Methods](#5-methods)
6. [Automatic selection](#6-automatic-selection)
7. [Accuracy indicator](#7-accuracy-indicator)
8. [Manual corrections and trend breaks](#8-manual-corrections-and-trend-breaks)
9. [Decisions on points the brief leaves open](#9-decisions-on-points-the-brief-leaves-open)
10. [Testing and test report](#10-testing-and-test-report)
11. [Files](#11-files)

## 1. Usage

```ruby
require "forecast_engine"

result = ForecastEngine.forecast(
  values,                 # Array<Numeric>, monthly, oldest first, no gaps (zeros and negatives allowed)
  start_month: 1,         # calendar month (1..12) of values[0]
  horizon: 12,            # 1..24 months
  seasonality: :auto,     # :auto | :seasonal | :non_seasonal (Strings are accepted too)
  seasonal_indices: nil,  # optional Array of 12 positive numbers, index 0 = January
  method: nil             # optional: a method key to fix the method (see section 6.1); nil or "auto" = automatic
)
```

`ForecastEngine.forecast` returns a read-only `ForecastEngine::Result`:

| Attribute | Content |
|---|---|
| `status` | `:ok`, or `:manual_required` when n < 3 |
| `length_category` | `:too_short` (n < 3), `:short` (3..11), `:medium` (12..24), `:long` (> 24) |
| `n`, `horizon` | series length and requested horizon |
| `method` | key of the selected method: `"ses"`, `"holt"`, `"ma_trend"`, `"ma_trend_seasonal"`, `"decomposition"`, `"holt_winters"`; nil when manual |
| `method_label` | human-readable name of the selected method |
| `params` | parameters of the selected method fitted on the full series (String keys) |
| `method_source`, `method_note` | `:auto` (automatic selection), `:user` (the fixed method was used) or `:fallback` (a fixed method could not be used for this series), with an explanation for `:user` and `:fallback`; nil when manual |
| `accuracy`, `accuracy_metric` | hold-out error of the selected method in percent, and `"MAPE"` or `"sMAPE"` |
| `traffic_light` | `:green`, `:amber`, `:red`; nil when manual |
| `seasonal` | final seasonality decision (true/false) |
| `seasonality_source` | `:user`, `:auto_detected`, or `:not_tested` (n < 24 and setting `:auto`) |
| `seasonality_test` | detection statistics (Hash) whenever n >= 24, also when the user's setting overrides them; nil otherwise |
| `seasonal_indices`, `seasonal_indices_source` | the 12 indices (January first) used for the seasonal methods and `:user` or `:computed`; nil when the series is not treated as seasonal or no indices are available |
| `holdout` | number of hold-out points h used in the back-test |
| `candidates` | one Hash per candidate method (see [section 6](#6-automatic-selection)) |
| `forecast` | Array of Floats, one per horizon month; `[]` when manual |

`Result#to_h` returns the same data as a JSON-friendly Hash (String keys, Symbols converted to Strings). `ForecastEngine.traffic_light(score)` maps a percentage to the traffic light. Invalid arguments (horizon outside 1..24, start month outside 1..12, indices that are not 12 positive numbers, values that are not finite numbers, an unknown seasonality setting) raise `ArgumentError`.

Manual corrections are applied with `ForecastEngine::Adjustment.apply`, described in [section 8](#8-manual-corrections-and-trend-breaks).

## 2. Conventions

* All series are monthly. Positions are 0-based: `y_0` is the oldest observation, `y_{n-1}` the latest.
* The calendar month of position t is `(start_month - 1 + t) mod 12`, with January = 0. Seasonal indices are always stored and passed January first, whatever month the series starts in.
* `S(m)` is the seasonal index of calendar month m. "Deseasonalise" means dividing by `S(month of t)`; "reseasonalise" means multiplying by it.
* A forecast h steps ahead refers to position `n - 1 + h`.
* Forecasts are not clamped. A falling trend can extrapolate below zero; whether to floor plans at zero is left to the application.

## 3. Eligibility by series length

| n | Category | Hold-out h | Candidates |
|---|---|---|---|
| n < 3 | `too_short` | none | none; status `:manual_required` (the user plans by hand) |
| 3 <= n < 12 | `short` | 3, reduced to n - 2 for n < 5 | SES; Holt (listed for every short series, back-tested only when n >= 6 and the training window has at least 4 points, i.e. from n = 7) |
| 12 <= n <= 24 | `medium` | 6 | SES, Holt, MA-trend; plus MA-trend x seasonal indices when the series is treated as seasonal |
| n > 24, seasonal | `long` | 12 | SES, Holt, classical multiplicative decomposition, Holt-Winters multiplicative |
| n > 24, not seasonal | `long` | 12 | SES, Holt, MA-trend (the brief's non-seasonal decomposition is the linear trend on the 3-point moving average) |

Minimum training-window lengths (a candidate whose window is shorter is listed with `"eligible" => false` and a note):

| Method | Minimum points | Reason |
|---|---|---|
| SES | 2 | initial level plus one error |
| Holt | 4 | decided for this prototype (initial trend needs 2 points; 4 leaves at least 2 errors to fit on) |
| MA-trend, MA-trend x indices | 4 | two 3-point moving-average values for a line |
| Decomposition | 14 | two 2x12 moving-average values for a line |
| Holt-Winters | 24 | two full seasons for the initial state; values must also be strictly positive |

## 4. Seasonality

### 4.1 Decision

The per-product setting from section 5.2 of the brief decides:

* `:seasonal` / `:non_seasonal`: the user's choice is final (`seasonality_source = :user`).
* `:auto` and n >= 24: the automatic test below decides (`:auto_detected`).
* `:auto` and n < 24: no test; the series is treated as not seasonal (`:not_tested`).

When n >= 24 the test statistics are reported in `seasonality_test` even if the user's setting overrides them, so the UI can show what the automatic test would have said.

### 4.2 Seasonal indices (ratio to moving average)

```
T_t   = (0.5*y_{t-6} + y_{t-5} + ... + y_{t+5} + 0.5*y_{t+6}) / 12        t = 6 .. n-7   (centred 2x12 MA)
r_t   = y_t / T_t
A(m)  = mean of r_t over all t in calendar month m
S(m)  = A(m) / mean(A(0..11))                                             (indices average 1)
```

At least 24 observations are needed so that every calendar month has a ratio. If a moving-average value or a resulting index is not positive, no indices are computed. User-entered indices (12 positive numbers) replace the computed ones in the decomposition and MA-trend x indices methods. They are used as entered and not rescaled; both methods deseasonalise before fitting the trend, so indices that do not average exactly 1 do not shift the forecast level.

### 4.3 Automatic detection (n >= 24)

The series is seasonal when both conditions hold:

1. **Lag-12 autocorrelation of the detrended series above 0.3.** The series is detrended by dividing by its OLS linear trend, `d_t = y_t / (a + b*t)`, and
   ```
   acf12 = sum_{t=12}^{n-1} (d_t - mean d)(d_{t-12} - mean d) / sum_{t=0}^{n-1} (d_t - mean d)^2
   ```
2. **Index spread above +/-5 %.** The ratio-to-moving-average indices of 4.2 satisfy `max S > 1.05` or `min S < 0.95`. `index_spread` reports `max |S(m) - 1|`.

If the linear trend is not positive somewhere in the series (so the ratio is undefined), the series is reported as not seasonal with a note. `seasonality_test` contains `seasonal`, `acf12`, `acf12_threshold`, `index_min`, `index_max`, `index_spread`, `index_spread_threshold` and `note`.

## 5. Methods

### 5.1 Simple exponential smoothing (`ses`)

```
level_0 = y_0
level_t = alpha * y_t + (1 - alpha) * level_{t-1}                  t = 1 .. n-1
one-step forecast of y_t: level_{t-1}
forecast(h) = level_{n-1}                                           (flat)
```

`alpha` is taken from the grid 0.05, 0.10, ..., 0.95 and minimises the in-sample sum of squared one-step errors over t = 1 .. n-1. Parameters: `alpha`.

### 5.2 Holt linear exponential smoothing (`holt`)

```
level_0 = y_0,  trend_0 = y_1 - y_0
one-step forecast of y_t: level_{t-1} + trend_{t-1}
level_t = alpha * y_t + (1 - alpha) * (level_{t-1} + trend_{t-1})
trend_t = beta * (level_t - level_{t-1}) + (1 - beta) * trend_{t-1}  t = 1 .. n-1
forecast(h) = level_{n-1} + h * trend_{n-1}
```

`alpha` and `beta` are searched on the same 0.05 grid (361 pairs) by minimising the in-sample SSE. Parameters: `alpha`, `beta`.

### 5.3 Linear trend on the 3-point moving average (`ma_trend`)

```
m_t = (y_{t-1} + y_t + y_{t+1}) / 3                                 t = 1 .. n-2
(a, b) = OLS fit of m_t = a + b*t
forecast(h) = a + b*(n - 1 + h)
```

Parameters: `intercept` (at t = 0, the first observation), `slope` (per month), `moving_average`.

### 5.4 MA-trend x seasonal indices (`ma_trend_seasonal`)

The seasonal variant for medium-length series:

```
d_t = y_t / S(month of t)
m_t = centred 3-point MA of d_t;  (a, b) = OLS fit of m_t = a + b*t
forecast(h) = (a + b*(n - 1 + h)) * S(month of n - 1 + h)
```

The indices are the user's, or (only possible at n = 24) those computed on the full series. A 3-point moving average is used on the deseasonalised series because a 2x12 moving average leaves at most 6 values on the training windows of this category (6 to 18 points).

### 5.5 Classical multiplicative decomposition (`decomposition`)

The seasonal method for long series:

```
S(m)  seasonal indices (4.2), or the user's indices
d_t = y_t / S(month of t)
T_t = centred 2x12 MA of d_t                                       t = 6 .. n-7
(a, b) = OLS fit of T_t = a + b*t
forecast(h) = (a + b*(n - 1 + h)) * S(month of n - 1 + h)
```

Following section 6.3 of the brief, the series is deseasonalised before the moving average. With computed indices this differs from the 2x12 moving average of the raw series only marginally; with user indices that do not average 1 it keeps the forecast at the right level. In the back-test the indices are estimated on the training window when it has at least 24 points; otherwise the full-series indices are reused (see [section 9](#9-decisions-on-points-the-brief-leaves-open)). Parameters: `intercept`, `slope`, `moving_average`.

### 5.6 Holt-Winters multiplicative (`holt_winters`)

Additive trend, multiplicative seasonality, period 12. The initial state is the state before the first observation:

```
level_{-1} = mean(y_0 .. y_11)
trend_{-1} = (mean(y_12 .. y_23) - mean(y_0 .. y_11)) / 12
s_j        = y_j / level_{-1}                                       j = 0 .. 11

for t = 0 .. n-1  (s_t is the seasonal factor for period t):
  one-step forecast of y_t: (level_{t-1} + trend_{t-1}) * s_t
  level_t  = alpha * y_t / s_t + (1 - alpha) * (level_{t-1} + trend_{t-1})
  trend_t  = beta * (level_t - level_{t-1}) + (1 - beta) * trend_{t-1}
  s_{t+12} = gamma * y_t / (level_{t-1} + trend_{t-1}) + (1 - gamma) * s_t

forecast(h) = (level_{n-1} + h * trend_{n-1}) * s_{n-1+h-12k},  k = floor((h - 1) / 12)
```

`s_p` is indexed by the period it applies to, so `s_{n-1+h}` for h <= 12 is the factor last updated a year before period n-1+h. The forecast uses the latest estimate of each month's factor, so factors repeat every 12 steps (Hyndman and Athanasopoulos, *Forecasting: Principles and Practice*). `alpha`, `beta` and `gamma` are searched on the coarser grid 0.1, ..., 0.9 (729 combinations) by minimising the SSE of all n one-step forecasts. The method needs at least 24 strictly positive values. Parameters: `alpha`, `beta`, `gamma`.

### 5.7 Grid search details

* The grids are built from integers (`i * 5 / 100.0`, `i / 10.0`), so each value is the double closest to its decimal (0.15, not 0.15000000000000002).
* Loops run in ascending order (alpha outermost) and keep the first strict minimum. On ties the smaller parameters win.
* The SSE loop stops early once the running sum reaches the best SSE found so far. This cannot change the result, because such a combination can no longer win. It keeps a full run on a 144-point seasonal series at about 25 ms.

## 6. Automatic selection

1. Determine the length category, the seasonality decision and the candidate list ([sections 3](#3-eligibility-by-series-length) and [4](#4-seasonality)).
2. Hold out the last h points (h = 3 if n < 12, 6 if 12 <= n <= 24, 12 if n > 24; for n < 5, h = n - 2 so the training window keeps the 2 points SES needs).
3. Fit every candidate on the first n - h points, with its parameters chosen on that window only, and forecast the h hold-out points.
4. Score each forecast with MAPE. If the series contains any zero, every candidate is scored with sMAPE instead:
   ```
   MAPE  = 100/h * sum |y - f| / |y|
   sMAPE = 100/h * sum 2|y - f| / (|y| + |f|)     (a period with y = f = 0 counts as 0)
   ```
5. Select the eligible candidate with the lowest score. On equal scores the earlier method in the order SES, Holt, MA-trend, MA-trend x indices, decomposition, Holt-Winters wins (the simpler one).
6. Refit the winner on the full series (parameters re-optimised, indices from the full series or the user) and forecast the horizon. If that refit cannot produce a finite forecast, the next-best candidate is used and the failure is recorded in the candidate's note. None of the test series triggered this fallback.

### 6.1 Fixed method (user setting)

Full-tier users can fix the method of a product or product group in its forecast settings ("set the basic parameters that influence the forecast", application 8.2 B). The engine receives it as `method:` and:

* still back-tests every candidate of the length category, so the fixed method's hold-out error can be compared with the others;
* selects the fixed method if it is a candidate for this series and could be back-tested (`method_source = :user`), even when another method scored better; the accuracy indicator shows the fixed method's own hold-out error;
* otherwise falls back to the automatic selection above (`method_source = :fallback`) and explains why in `method_note`, e.g. Holt-Winters requested for a non-seasonal or too short series.

A second parameter, *use history from*, is applied by the application before calling the engine: actuals before that month are left out of `values`.

Every candidate is returned in `result.candidates` as a Hash with String keys:

| Key | Content |
|---|---|
| `method`, `label` | method key and name |
| `eligible` | false when the method could not be back-tested (window too short, no seasonal indices, non-positive values for Holt-Winters) |
| `params` | parameters fitted on the training window (`{}` if not eligible) |
| `score` | hold-out MAPE or sMAPE in percent (nil if not eligible) |
| `note` | why the candidate is not eligible, or where its seasonal indices came from |
| `selected` | true for the winner |

## 7. Accuracy indicator

`accuracy` is the winner's hold-out score in percent; `accuracy_metric` tells whether it is MAPE or sMAPE. The traffic light is green below 10 %, amber from 10 % to 25 % inclusive, red above 25 %. The same value is meant to be shown in the reports.

## 8. Manual corrections and trend breaks

```ruby
ForecastEngine::Adjustment.apply(
  base:,                 # Array<Float|nil>: engine forecast per horizon period (nil = no engine value)
  start_month:,          # calendar month (1..12) of base[0]
  overrides: {},         # {index => value} entered by the user (Integer or digit-String keys)
  breaks: [],            # indexes where a trend break starts
  seasonal_indices: nil  # 12 indices, January first; nil = all 1.0
)
# => { values: [...], segments: [{ "from", "to", "intercept", "slope", "anchors", "basis" }, ...] }
```

Rules (brief 6.6):

* **Override.** Outside any break segment, the value is the user's value if there is one, otherwise the engine forecast.
* **Segments.** A break at index t starts a segment that runs to the index before the next break, or to the end of the horizon. Before the first break the engine forecast is kept.
* **Anchors.** The overrides inside a segment are its anchors. They are deseasonalised (`v / S(month)`) and a line `a + b*i` over the horizon index i is fitted:
  * two or more anchors: OLS line through them (`basis = "anchors"`);
  * one anchor: line through it with the slope of the OLS line fitted to the deseasonalised engine forecast over the segment, or slope 0 if that forecast has fewer than two values (`"anchor_with_base_slope"`);
  * no anchors: the segment keeps the engine forecast; the line fitted to the deseasonalised forecast is still returned for drawing, or nil without forecast values (`"base"`).
* **Values.** With anchors, a segment period gets the user's value at an anchor and `(a + b*i) * S(month of i)` everywhere else. The seasonal pattern is kept and later periods are recalculated.
* **Line.** The deseasonalised trend line at index i is `intercept + slope * i`. The chart can draw it, and a dragged line can be turned into values by the same formula.

Indexes outside the horizon and non-numeric values raise `ArgumentError`.

## 9. Decisions on points the brief leaves open

1. **Detrending for the lag-12 autocorrelation.** The series is divided by its OLS linear trend instead of a moving average, so the test also works at n = 24. A 2x12 moving average would leave only 12 points there.
2. **Indices for the +/-5 % test.** These are the ratio-to-2x12-moving-average indices of 4.2, the same ones the seasonal methods use.
3. **Very short series.** h is reduced to n - 2 for n < 5 so that SES keeps 2 training points. A candidate whose minimum training length is not met is listed with `eligible = false` and a note.
4. **Holt minimum.** Holt needs at least 4 training points. In the short category it is a candidate only from n = 6 (brief), and with h = 3 it can be back-tested from n = 7. It is still listed, with a note, for n = 3..6.
5. **Seasonal indices in short training windows.** When a seasonal method's training window has fewer than 24 points, the indices estimated on the full series (or the user's indices) are reused, and the candidate note says so. This affects decomposition for n = 26..35 and MA-trend x indices with computed indices (n = 24). The back-test is then slightly optimistic for that candidate, because the indices have seen the hold-out period.
6. **Minimum lengths of the trend methods.** MA-trend needs 4 points and decomposition 14, so that the moving average gives at least two values for the line. Decomposition is therefore not back-testable at n = 25 (13 training points).
7. **Holt-Winters.** Needs 24 training points (two seasons for the initial state) and strictly positive values, so it is first back-tested at n = 36. It always estimates its own seasonal factors; user indices are not used.
8. **MA-trend x indices in the medium category.** It is a candidate when the series is treated as seasonal (by the user, or auto-detected at n = 24) and indices are available (the user's, or computed at n = 24). If the series is treated as seasonal but no indices are available, the candidate is listed as not eligible with a note asking for indices.
9. **User indices** override computed indices in decomposition and MA-trend x indices. They are used only when the series is treated as seasonal; with the setting `:auto` and n < 24 the series is not tested and the indices are not used.
10. **Initialisation.** SES: level y_0. Holt: level y_0 and trend y_1 - y_0 after the first observation. Holt-Winters: first-year mean, year-on-year slope / 12 and first-year ratios before the first observation. The statsmodels reference uses the same values through its `known` initialisation. For Holt, statsmodels' pre-sample state equivalent to ours is level 2y_0 - y_1 and trend y_1 - y_0.
11. **Seasonal methods and non-positive data.** Multiplicative seasonality is undefined for non-positive values. Detection is skipped when the linear trend is not positive, computed indices require a positive moving average, and Holt-Winters requires strictly positive values. SES, Holt and MA-trend accept any values.
12. **Ties** go to the simpler method (order in [section 6](#6-automatic-selection)).

## 10. Testing and test report

### 10.1 Unit specs

The specs are in `spec/lib/forecast_engine/` and need only the `rspec` gem (no Rails):

```sh
MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD:/app" -w /app ruby:3.4 \
  bash -c "gem install rspec --no-document -q && rspec spec/lib/forecast_engine"
```

(`MSYS_NO_PATHCONV=1` is only needed in Git Bash on Windows. With Ruby and rspec installed locally, `rspec spec/lib/forecast_engine` is enough.)

There are 141 examples, all passing. They cover:

* **Every method against hand-calculated examples**: SES and Holt recursions step by step, MA-trend on a 6-point series, MA-trend x indices and decomposition on series with a known trend and seasonal pattern, and the Holt-Winters initial state and first two recursion steps. The grid searches are compared against brute force.
* **Helpers**: OLS, 3-point and 2x12 moving averages, autocorrelation.
* **Seasonal indices and detection**: a hand-calculated n = 24 case, January-first alignment, each of the two detection conditions failing on its own, and series whose trend is not positive.
* **Eligibility and selection per length category**: hold-out lengths, Holt below n = 7, missing indices, Holt-Winters and decomposition training minimums, user overrides of the seasonality setting and the indices, ties, the refit and its fallback, and the sMAPE switch.
* **Accuracy measures and traffic-light boundaries.**
* **`Adjustment` rules**: overrides, one, several or no anchors, seasonal indices, several breaks.
* **Argument validation, the JSON form of the result, and run time**: a 144-point seasonal series with horizon 24 must finish in under one second. It takes about 25 ms.
* **The statsmodels reference check** (10.2).

### 10.2 Reference check against Python statsmodels

`script/reference/generate_reference.py` downloads the real AirPassengers series (Box and Jenkins; monthly international airline passengers, 1949-01 to 1960-12, n = 144) from the Rdatasets collection through `statsmodels.datasets.get_rdataset`. It writes the series to `data/samples/air_passengers.csv` and stores statsmodels outputs in `spec/fixtures/forecast_engine/reference.json`:

* SES, Holt and Holt-Winters (additive trend, multiplicative season) with fixed parameters and `known` initial values matching the engine: fitted values, SSE, final states and 24-month forecasts. SES and Holt are checked on AirPassengers and on a short 10-point series, Holt-Winters on AirPassengers with two parameter sets.
* The grid-search optimum found by evaluating the statsmodels SSE on the engine's grids.
* `seasonal_decompose(model="multiplicative", period=12)`: the 2x12 moving-average trend and the seasonal indices.

To regenerate the fixture and the CSV (network access needed):

```sh
MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD:/app" -w /app python:3.12-slim \
  bash -c "pip install -q statsmodels pandas && python script/reference/generate_reference.py"
```

`spec/lib/forecast_engine/reference_spec.rb` requires agreement to a relative difference of 1e-9. `ruby -Ilib script/reference/compare_reference.rb` prints the actual differences. Results with statsmodels 0.15.0 and numpy 2.5.5:

| Check | Values | Max abs. difference | Max rel. difference |
|---|---:|---:|---:|
| SES air_passengers (alpha 0.35): fitted | 144 | 0.00e+00 | 0.00e+00 |
| SES air_passengers (alpha 0.35): SSE | 1 | 1.16e-10 | 4.04e-16 |
| SES air_passengers (alpha 0.35): forecast | 24 | 0.00e+00 | 0.00e+00 |
| SES short_trend (alpha 0.6): fitted | 10 | 0.00e+00 | 0.00e+00 |
| SES short_trend (alpha 0.6): SSE | 1 | 0.00e+00 | 0.00e+00 |
| SES short_trend (alpha 0.6): forecast | 24 | 0.00e+00 | 0.00e+00 |
| Holt air_passengers (alpha 0.6, beta 0.15): fitted | 144 | 0.00e+00 | 0.00e+00 |
| Holt air_passengers (alpha 0.6, beta 0.15): SSE | 1 | 0.00e+00 | 0.00e+00 |
| Holt air_passengers (alpha 0.6, beta 0.15): final level, trend | 2 | 0.00e+00 | 0.00e+00 |
| Holt air_passengers (alpha 0.6, beta 0.15): forecast | 24 | 0.00e+00 | 0.00e+00 |
| Holt short_trend (alpha 0.4, beta 0.2): fitted | 10 | 0.00e+00 | 0.00e+00 |
| Holt short_trend (alpha 0.4, beta 0.2): SSE | 1 | 0.00e+00 | 0.00e+00 |
| Holt short_trend (alpha 0.4, beta 0.2): final level, trend | 2 | 0.00e+00 | 0.00e+00 |
| Holt short_trend (alpha 0.4, beta 0.2): forecast | 24 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.3, 0.1, 0.4): initial state | 14 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.3, 0.1, 0.4): fitted | 144 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.3, 0.1, 0.4): SSE | 1 | 3.64e-12 | 1.83e-16 |
| Holt-Winters air_passengers (0.3, 0.1, 0.4): final level, trend, seasonal factors | 14 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.3, 0.1, 0.4): forecast (textbook formula on statsmodels states) | 24 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.3, 0.1, 0.4): statsmodels forecast(), steps other than 12 and 24 | 22 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.7, 0.2, 0.9): initial state | 14 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.7, 0.2, 0.9): fitted | 144 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.7, 0.2, 0.9): SSE | 1 | 1.46e-11 | 1.67e-16 |
| Holt-Winters air_passengers (0.7, 0.2, 0.9): final level, trend, seasonal factors | 14 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.7, 0.2, 0.9): forecast (textbook formula on statsmodels states) | 24 | 0.00e+00 | 0.00e+00 |
| Holt-Winters air_passengers (0.7, 0.2, 0.9): statsmodels forecast(), steps other than 12 and 24 | 22 | 0.00e+00 | 0.00e+00 |
| Decomposition air_passengers: 2x12 MA trend | 132 | 1.14e-13 | 3.36e-16 |
| Decomposition air_passengers: seasonal indices | 12 | 3.33e-16 | 3.33e-16 |

| Grid search | Series | statsmodels argmin | Engine | Same | SSE rel. difference |
|---|---|---|---|---|---:|
| SES | air_passengers | 0.95 | 0.95 | yes | 0.00e+00 |
| SES | short_trend | 0.95 | 0.95 | yes | 0.00e+00 |
| Holt | air_passengers | 0.95, 0.05 | 0.95, 0.05 | yes | 3.32e-16 |
| Holt | short_trend | 0.15, 0.9 | 0.15, 0.9 | yes | 0.00e+00 |
| Holt-Winters | air_passengers | 0.3, 0.1, 0.6 | 0.3, 0.1, 0.6 | yes | 2.06e-16 |

The largest relative difference is 4e-16, which is rounding at machine precision. The recursions are the same arithmetic.

**Holt-Winters forecast at steps 12 and 24.** statsmodels' `forecast()` differs from the engine at forecast steps 12 and 24 only. In `statsmodels/tsa/holtwinters/model.py` (`_predict`), the line `s[nobs + m - 1 :] = [s[(nobs - 1) + j % m] ...]` replaces the seasonal factor updated with the last observation by the factor of the previous cycle. Every 12th step therefore uses a factor one season older than the textbook formula (5.6). The engine's fitted values, SSE and final states, including all 12 updated seasonal factors that statsmodels itself reports in `season`, agree exactly. The fixture therefore stores the forecast built from statsmodels' final states with the textbook formula, and the engine matches it exactly. The engine also matches statsmodels' own `forecast()` at the other 22 of 24 steps. For reference, the two step values:

| Model | Engine step 12 | statsmodels step 12 | Engine step 24 | statsmodels step 24 |
|---|---:|---:|---:|---:|
| Holt-Winters air_passengers (0.3, 0.1, 0.4) | 472.9656 | 473.8153 | 513.3464 | 514.2687 |
| Holt-Winters air_passengers (0.7, 0.2, 0.9) | 587.6260 | 502.4894 | 694.0697 | 593.5112 |

### 10.3 Benchmark (algorithm test report)

The benchmark set is AirPassengers (`data/samples/air_passengers.csv`) plus 20 synthetic series (`data/samples/benchmark_series.csv`). The synthetic series cover every length category with and without trend and seasonality, plus one intermittent series with zeros. Both files use the app's upload format (`product_code,product_name,period,value,group_code`). The synthetic series end in 2026-11 and are grouped by length category in `group_code`.

The synthetic series follow `y_t = (level + slope*t) * S(month) * (1 + noise*z_t)`, rounded to whole units, with `S(month) = 1 + amplitude * sin(2*pi*(month - 3)/12)` (peak in July) and standard-normal `z_t` from a seeded generator, one seed per series. The intermittent series is zero with probability 0.3. The parameters of each series are listed in `script/reference/generate_benchmark_series.rb`.

To regenerate the synthetic series and rerun the benchmark:

```sh
MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD:/app" -w /app ruby:3.4 \
  bash -c "ruby script/reference/generate_benchmark_series.rb && ruby -Ilib script/benchmark_engine.rb"
```

The benchmark runs every series with horizon 12 and automatic seasonality. Results (scores are hold-out errors in percent; the selected method is in bold; "n/e" means the method is a candidate for the category but could not be back-tested, see section 3; blank means not a candidate):

| Series | Description | n | Category | Seasonal | h | SES | Holt | MA-trend | MA-trend × SI | Decomp. | Holt-Winters | Selected | Accuracy |
|---|---|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---|---|
| AIRPASS | International airline passengers 1949-1960 (AirPassengers) | 144 | long | yes (auto) | 12 | 14.5 | 13.9 |  |  | 7.1 | **3.5** | holt_winters | 3.5% MAPE (green) |
| SYN-01 | Flat demand (n=2) | 2 | too_short | no (not tested) |  |  |  |  |  |  |  | manual planning |  |
| SYN-02 | Flat demand (n=3) | 3 | short | no (not tested) | 1 | **5.6** | n/e |  |  |  |  | ses | 5.6% MAPE (green) |
| SYN-03 | Rising trend (n=5) | 5 | short | no (not tested) | 3 | **15.4** | n/e |  |  |  |  | ses | 15.4% MAPE (amber) |
| SYN-04 | Flat demand (n=8) | 8 | short | no (not tested) | 3 | **6.5** | 30.3 |  |  |  |  | ses | 6.5% MAPE (green) |
| SYN-05 | Rising trend (n=10) | 10 | short | no (not tested) | 3 | **2.3** | 9.6 |  |  |  |  | ses | 2.3% MAPE (green) |
| SYN-06 | Falling trend (n=11) | 11 | short | no (not tested) | 3 | 9.4 | **2.3** |  |  |  |  | holt | 2.3% MAPE (green) |
| SYN-07 | Flat demand (n=12) | 12 | medium | no (not tested) | 6 | 4.2 | 6.6 | **3.6** |  |  |  | ma_trend | 3.6% MAPE (green) |
| SYN-08 | Rising trend (n=15) | 15 | medium | no (not tested) | 6 | 16.6 | 31.2 | **6.0** |  |  |  | ma_trend | 6.0% MAPE (green) |
| SYN-09 | Seasonal without trend (n=18) | 18 | medium | no (not tested) | 6 | **13.0** | 60.4 | 45.8 |  |  |  | ses | 13.0% MAPE (amber) |
| SYN-10 | Rising trend and seasonal (n=21) | 21 | medium | no (not tested) | 6 | **8.6** | 29.7 | 24.9 |  |  |  | ses | 8.6% MAPE (green) |
| SYN-11 | Rising trend and seasonal (n=24) | 24 | medium | yes (auto) | 6 | 9.8 | 62.2 | 16.2 | **4.1** |  |  | ma_trend_seasonal | 4.1% MAPE (green) |
| SYN-12 | Rising trend (n=24) | 24 | medium | no (auto) | 6 | 7.6 | 6.9 | **6.6** |  |  |  | ma_trend | 6.6% MAPE (green) |
| SYN-13 | Intermittent demand with zeros (n=20) | 20 | medium | no (not tested) | 6 | 134.0 | **123.2** | 143.0 |  |  |  | holt | 123.2% sMAPE (red) |
| SYN-14 | Flat demand (n=30) | 30 | long | no (auto) | 12 | **3.5** | 4.4 | 6.5 |  |  |  | ses | 3.5% MAPE (green) |
| SYN-15 | Rising trend (n=36) | 36 | long | no (auto) | 12 | 8.0 | 2.7 | **2.5** |  |  |  | ma_trend | 2.5% MAPE (green) |
| SYN-16 | Seasonal without trend (n=48) | 48 | long | yes (auto) | 12 | 22.3 | 141.0 |  |  | **4.4** | 6.0 | decomposition | 4.4% MAPE (green) |
| SYN-17 | Rising trend and seasonal (n=60) | 60 | long | yes (auto) | 12 | 15.3 | 88.5 |  |  | **2.5** | 3.1 | decomposition | 2.5% MAPE (green) |
| SYN-18 | Falling trend (n=72) | 72 | long | no (auto) | 12 | 8.8 | 5.4 | **2.7** |  |  |  | ma_trend | 2.7% MAPE (green) |
| SYN-19 | Rising trend and seasonal with high noise (n=96) | 96 | long | yes (auto) | 12 | 17.4 | 20.7 |  |  | **10.5** | 11.8 | decomposition | 10.5% MAPE (amber) |
| SYN-20 | Seasonal with falling trend (n=120) | 120 | long | yes (auto) | 12 | 10.4 | 10.8 |  |  | 7.7 | **7.2** | holt_winters | 7.2% MAPE (green) |

Selected methods:

| Method | Selected | Short | Medium | Long |
|---|---:|---:|---:|---:|
| SES | 7 | 4 | 2 | 1 |
| Holt | 2 | 1 | 1 | 0 |
| MA-trend | 5 | 0 | 3 | 2 |
| MA-trend × SI | 1 | 0 | 1 | 0 |
| Decomposition | 3 | 0 | 0 | 3 |
| Holt-Winters | 2 | 0 | 0 | 2 |

The engine took 0.065 s for all 21 series and 0.024 s for AirPassengers, the slowest (Ruby 3.4.13 in Docker). Timings vary slightly between runs; the scores do not.

Observations:

* **Accuracy.** 16 of the 20 forecast series are green, 3 amber and 1 red. AirPassengers is forecast by Holt-Winters with a 3.5 % hold-out MAPE.
* **Seasonal series.** All six seasonal series with n >= 24 (AirPassengers and five synthetic) are detected, and a seasonal method wins on each: decomposition 3 times, Holt-Winters twice, MA-trend x indices once (SYN-11 at n = 24, where detection and computed indices first become available). On all five long seasonal series both seasonal methods beat SES and Holt.
* **Non-seasonal series** with n >= 24 are not flagged (SYN-12, 14, 15, 18).
* **Seasonal series below 24 points.** SYN-09 and SYN-10 are not tested, as the brief specifies, and are forecast with non-seasonal methods (13.0 % and 8.6 %). Users on the full tier can mark such series seasonal and enter indices, which adds the MA-trend x indices candidate.
* **Trend series.** MA-trend wins on all four non-seasonal trending series with n >= 12 (SYN-08, 12, 15, 18). In short series SES often wins, because three noisy hold-out points favour a flat forecast (SYN-05).
* **Holt.** Holt is selected only twice. With alpha and beta chosen by in-sample SSE it reacts strongly to the last seasonal swing (141 % on SYN-16). The back-test catches this, which is the purpose of the selection step.
* **Intermittent demand.** SYN-13 has zeros, so it is scored with sMAPE and ends red. None of the methods in the brief is designed for intermittent demand. The red light correctly flags the forecast as unreliable.

## 11. Files

| Path | Content |
|---|---|
| `lib/forecast_engine.rb` | entry point: `ForecastEngine.forecast`, `.traffic_light`, `.length_category` |
| `lib/forecast_engine/selector.rb` | eligibility, seasonality decision, back-test, selection, refit |
| `lib/forecast_engine/methods/*.rb` | SES, Holt, MA-trend, MA-trend x indices, decomposition, Holt-Winters |
| `lib/forecast_engine/seasonality.rb` | seasonal indices and detection |
| `lib/forecast_engine/accuracy.rb` | MAPE, sMAPE, traffic light |
| `lib/forecast_engine/adjustment.rb` | manual corrections and trend breaks |
| `lib/forecast_engine/stats.rb`, `grid.rb`, `validation.rb`, `result.rb` | helpers, parameter grids, argument checks, result object |
| `spec/lib/forecast_engine/` | unit specs and the reference check |
| `spec/fixtures/forecast_engine/reference.json` | statsmodels reference outputs |
| `script/reference/generate_reference.py` | builds the reference fixture and `air_passengers.csv` |
| `script/reference/compare_reference.rb` | prints the reference-check differences |
| `script/reference/generate_benchmark_series.rb` | builds `benchmark_series.csv` |
| `script/benchmark_engine.rb` | prints the benchmark table |
| `data/samples/air_passengers.csv`, `data/samples/benchmark_series.csv` | benchmark data in the upload format |
