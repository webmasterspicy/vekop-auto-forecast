#!/usr/bin/env python3
"""Reference outputs from Python statsmodels for the forecast engine specs.

Writes
  data/samples/air_passengers.csv               the real AirPassengers series
  spec/fixtures/forecast_engine/reference.json  statsmodels outputs

Run from the repository root (needs network access for pip and for the
AirPassengers download from the Rdatasets collection):

  docker run --rm -v "$PWD:/app" -w /app python:3.12-slim \
    bash -c "pip install -q statsmodels pandas && python script/reference/generate_reference.py"

What is compared (brief 6.7):
  * SES, Holt and Holt-Winters (additive trend, multiplicative season) with
    fixed smoothing parameters and "known" initial values that reproduce the
    engine's initialisation: fitted values, SSE, final states, forecasts.
  * Grid search: the parameter combination with the lowest statsmodels SSE on
    the engine's grids (0.05 step for SES/Holt, 0.1 step for Holt-Winters).
  * Classical multiplicative decomposition (seasonal_decompose, period 12):
    the 2x12 centred moving-average trend and the seasonal indices.

Initialisation: statsmodels' known initial values describe the state before
the first observation. The engine starts Holt from level y0 and trend y1 - y0
after the first observation, which is the same as a pre-sample state of
level 2*y0 - y1 and trend y1 - y0. SES (level y0) and Holt-Winters (first-
and second-year means) use the same convention in both implementations.
"""

import json
import math
import pathlib
import warnings

import numpy as np
import pandas as pd
import statsmodels
import statsmodels.api as sm
from statsmodels.tsa.holtwinters import ExponentialSmoothing, Holt, SimpleExpSmoothing
from statsmodels.tsa.seasonal import seasonal_decompose

ROOT = pathlib.Path(__file__).resolve().parents[2]
AIR_CSV = ROOT / "data" / "samples" / "air_passengers.csv"
FIXTURE = ROOT / "spec" / "fixtures" / "forecast_engine" / "reference.json"

# The engine's parameter grids, built the same way (closest double to each decimal).
FINE = [i * 5 / 100 for i in range(1, 20)]
COARSE = [i / 10 for i in range(1, 10)]
HORIZON = 24
PERIOD = 12

# Arbitrary short test series (10 months, upward drift) for SES/Holt on few points.
SHORT_SERIES = [23.0, 25.0, 24.0, 28.0, 30.0, 29.0, 33.0, 35.0, 34.0, 38.0]


def floats(values):
    return [float(v) for v in values]


def fetch_air_passengers():
    """Monthly totals of international airline passengers, 1949-1960 (Box & Jenkins)."""
    data = sm.datasets.get_rdataset("AirPassengers", "datasets").data
    value_column = [c for c in data.columns if c not in ("rownames", "time")][-1]
    times = data["time"].to_numpy(dtype=float)
    values = data[value_column].to_numpy(dtype=float)
    periods = []
    for t in times:
        year = int(math.floor(t + 1e-6))
        month = int(round((t - year) * 12)) + 1
        periods.append(f"{year:04d}-{month:02d}")
    if len(values) != 144 or periods[0] != "1949-01" or periods[-1] != "1960-12":
        raise SystemExit(f"unexpected AirPassengers layout: {len(values)} rows, {periods[0]}..{periods[-1]}")
    return periods, values


def write_air_csv(periods, values):
    lines = ["product_code,product_name,period,value,group_code"]
    for period, value in zip(periods, values):
        text = str(int(value)) if float(value).is_integer() else repr(float(value))
        lines.append(f"AIRPASS,International airline passengers 1949-1960 (AirPassengers),{period},{text},REFERENCE")
    AIR_CSV.parent.mkdir(parents=True, exist_ok=True)
    AIR_CSV.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def ses_model(y):
    return SimpleExpSmoothing(y, initialization_method="known", initial_level=y[0])


def holt_model(y):
    return Holt(y, initialization_method="known", initial_level=2 * y[0] - y[1], initial_trend=y[1] - y[0])


def hw_initial_state(y):
    level = float(np.mean(y[:PERIOD]))
    trend = float((np.mean(y[PERIOD:2 * PERIOD]) - level) / PERIOD)
    seasonal = y[:PERIOD] / level
    return level, trend, seasonal


def hw_model(y):
    level, trend, seasonal = hw_initial_state(y)
    return ExponentialSmoothing(
        y, trend="add", seasonal="mul", seasonal_periods=PERIOD, initialization_method="known",
        initial_level=level, initial_trend=trend, initial_seasonal=seasonal,
    )


def ses_reference(name, y, alpha):
    res = ses_model(y).fit(smoothing_level=alpha, optimized=False)
    return {
        "series": name, "alpha": alpha, "initial_level": float(y[0]),
        "fitted": floats(res.fittedvalues), "sse": float(res.sse),
        "final_level": float(res.level[-1]), "forecast": floats(res.forecast(HORIZON)),
    }


def holt_reference(name, y, alpha, beta):
    res = holt_model(y).fit(smoothing_level=alpha, smoothing_trend=beta, optimized=False)
    return {
        "series": name, "alpha": alpha, "beta": beta,
        "initial_level": float(2 * y[0] - y[1]), "initial_trend": float(y[1] - y[0]),
        "fitted": floats(res.fittedvalues), "sse": float(res.sse),
        "final_level": float(res.level[-1]), "final_trend": float(res.trend[-1]),
        "forecast": floats(res.forecast(HORIZON)),
    }


def hw_reference(name, y, alpha, beta, gamma):
    """Holt-Winters reference.

    statsmodels' forecast() (holtwinters/model.py, `s[nobs + m - 1 :] = ...`)
    replaces the seasonal factor updated with the last observation by the factor
    of the previous cycle, so its forecasts at steps 12, 24, ... use a seasonal
    factor one season older than the textbook formula
        y(n+h) = (level_n + h * trend_n) * s(n + h - m*(k+1)),  k = floor((h-1)/m)
    (Hyndman & Athanasopoulos). The fixture therefore stores the final states
    from statsmodels, the textbook forecast built from them ("forecast"), and
    statsmodels' own forecast() ("statsmodels_forecast") for comparison.
    """
    level, trend, seasonal = hw_initial_state(y)
    res = hw_model(y).fit(smoothing_level=alpha, smoothing_trend=beta, smoothing_seasonal=gamma, optimized=False)
    final_level = float(res.level[-1])
    final_trend = float(res.trend[-1])
    # res.season[k] is the factor estimated from observation k, i.e. the factor for period k + m,
    # so the last m entries are the factors for forecast steps 1..m.
    next_factors = floats(res.season[-PERIOD:])
    textbook = [(final_level + h * final_trend) * next_factors[(h - 1) % PERIOD] for h in range(1, HORIZON + 1)]
    return {
        "series": name, "alpha": alpha, "beta": beta, "gamma": gamma,
        "initial_level": level, "initial_trend": trend, "initial_seasonal": floats(seasonal),
        "fitted": floats(res.fittedvalues), "sse": float(res.sse),
        "final_level": final_level, "final_trend": final_trend, "next_seasonal_factors": next_factors,
        "forecast": textbook,
        "statsmodels_forecast": floats(res.forecast(HORIZON)),
    }


def decomposition_reference(name, y):
    result = seasonal_decompose(y, model="multiplicative", period=PERIOD)
    return {
        "series": name,
        "trend": [None if math.isnan(v) else float(v) for v in result.trend],
        "seasonal_indices": floats(result.seasonal[:PERIOD]),
    }


def best(candidates):
    """First combination with the strictly lowest SSE, in grid order (as in the engine)."""
    best_params, best_sse = None, math.inf
    for params, sse in candidates:
        if sse < best_sse:
            best_params, best_sse = params, sse
    return best_params, best_sse


def grid_ses(name, y):
    model = ses_model(y)
    params, sse = best(((a,), model.fit(smoothing_level=a, optimized=False).sse) for a in FINE)
    return {"series": name, "alpha": params[0], "sse": float(sse)}


def grid_holt(name, y):
    model = holt_model(y)
    params, sse = best(
        ((a, b), model.fit(smoothing_level=a, smoothing_trend=b, optimized=False).sse)
        for a in FINE for b in FINE
    )
    return {"series": name, "alpha": params[0], "beta": params[1], "sse": float(sse)}


def grid_hw(name, y):
    model = hw_model(y)
    params, sse = best(
        ((a, b, g), model.fit(smoothing_level=a, smoothing_trend=b, smoothing_seasonal=g, optimized=False).sse)
        for a in COARSE for b in COARSE for g in COARSE
    )
    return {"series": name, "alpha": params[0], "beta": params[1], "gamma": params[2], "sse": float(sse)}


def main():
    warnings.simplefilter("ignore")
    periods, air = fetch_air_passengers()
    write_air_csv(periods, air)
    short = np.array(SHORT_SERIES, dtype=float)

    fixture = {
        "generated_by": "script/reference/generate_reference.py",
        "statsmodels_version": statsmodels.__version__,
        "numpy_version": np.__version__,
        "pandas_version": pd.__version__,
        "horizon": HORIZON,
        "series": {
            "air_passengers": {"start_month": 1, "first_period": periods[0], "values": floats(air)},
            "short_trend": {"start_month": 1, "values": floats(short)},
        },
        "ses": [
            ses_reference("air_passengers", air, 0.35),
            ses_reference("short_trend", short, 0.6),
        ],
        "holt": [
            holt_reference("air_passengers", air, 0.6, 0.15),
            holt_reference("short_trend", short, 0.4, 0.2),
        ],
        "holt_winters": [
            hw_reference("air_passengers", air, 0.3, 0.1, 0.4),
            hw_reference("air_passengers", air, 0.7, 0.2, 0.9),
        ],
        "decomposition": [decomposition_reference("air_passengers", air)],
        "grid_search": {
            "ses": [grid_ses("air_passengers", air), grid_ses("short_trend", short)],
            "holt": [grid_holt("air_passengers", air), grid_holt("short_trend", short)],
            "holt_winters": [grid_hw("air_passengers", air)],
        },
    }

    FIXTURE.parent.mkdir(parents=True, exist_ok=True)
    FIXTURE.write_text(json.dumps(fixture, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {AIR_CSV.relative_to(ROOT)} ({len(air)} months)")
    print(f"wrote {FIXTURE.relative_to(ROOT)} (statsmodels {statsmodels.__version__})")
    for kind, rows in fixture["grid_search"].items():
        for row in rows:
            print(f"grid {kind:12s} {row}")


if __name__ == "__main__":
    main()
