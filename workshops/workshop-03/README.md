# Workshop 3: Time Series Analysis in R

**Course:** BINF 901 Advanced Data Analysis · **Lecture links:** Time Series I (decomposition, stationarity, AR/MA/ARIMA) & Serial Correlation (HAC SEs) · **Capstone link:** Phases 1–3 (stationarity audit, persistence, AR(1) innovations for shock detection)

## What you will be able to do afterwards

1. Explain why row order is information in time series, and verify strict chronological monthly spacing with `stopifnot()`.
2. Decide when to log-transform a series (strictly positive multiplicative swings) and when **not** to (`stress`, temperatures, rates).
3. Decompose series into trend, season, and remainder with `decompose()` and `stl()`, and compute seasonally adjusted comparisons.
4. Assess stationarity jointly with halves checks, ACF plots, ADF (`ur.df(..., lags = 12)`), and KPSS (opposite null hypotheses!).
5. Apply first (`Δ`) and seasonal (`Δ₁₂`) differencing without over-differencing.
6. Recognize spurious regressions between unrelated random walks and report Newey-West HAC standard errors when residuals are serially correlated.
7. Fit AR/MA/ARIMA models, check Ljung-Box white-noise residuals, evaluate forecasts on a **chronological holdout**, and extract AR(1) innovations to flag unexpected shock episodes.
8. **Audit AI-generated time-series scripts** for silent bugs (future leakage, raw seasonal headlines, default 1-lag ADF, backwards KPSS, `log()` on negatives).

## How this workshop teaches code

Time-series code often runs with zero R errors while delivering completely backwards conclusions. Every file uses:

- **PRIMM** (`[PREDICT]` → `[RUN & INVESTIGATE]` → `[MODIFY / SABOTAGE]` → `[MAKE]`)
- **Use–Modify–Create** progression across the walkthrough and `exercises.qmd`
- **Parsons Problems & Erroneous Examples**: reorder 7 shuffled workflow steps and audit `02_audit_buggy_ts.R` (**6 silent bugs**)
- **AI-Era Verification**: protect chronological order, lag specifications, and sign/test directions with explicit `stopifnot()` guardrails.

## Files in this folder

| File | What it is | Who uses it |
|---|---|---|
| `01_prepare_ts.R` | Pipeline step: `data/raw/macro_stress_ts.csv` → clean dated data + spacing checks | Everyone; sourced by other files |
| `workshop-03-walkthrough.R` | Main interactive teaching script with `[PREDICT]`, `[SABOTAGE]`, and `[AI AUDIT]` checkpoints | Live session |
| `02_audit_buggy_ts.R` | Runnable AI-generated script with **6 silent bugs** and zero R errors | Pair debugging exercise |
| `02_audit_buggy_ts_solutions.R` | Fixed version with automated `stopifnot()` guardrails | After attempting the audit |
| `exercises.qmd` | Use–Modify–Debug/Reorder–Create exercises (Parsons problem, `co2` holdout, Capstone cutoff check) | Students |
| `solutions.qmd` | Worked code and written answers | Students, after trying |
| `report.qmd` | Reproducible portfolio report template (Quarto) | Deliverable model |
| `glossary.md` | Jargon → plain words → Workshop 3 & Capstone examples | Reference |

## Datasets

- `data/raw/macro_stress_ts.csv`: 240 simulated monthly observations (`2006-01` to `2025-12`) of `stress` and `growth`.
- Four built-in R time series: `AirPassengers`, `co2`, `nottem`, and `EuStockMarkets[, "DAX"]`. See `data/README.md` and `data/metadata/workshop-03/macro_stress_ts_dictionary.csv`.

## Before the session

1. Open `advanced-data-analysis-r.Rproj` in RStudio.
2. In the **Console**, install and load Workshop 3 packages:

```r
source("scripts/setup.R")
setup_workshop(3)
```

3. Build the clean time-series dataset:

```r
source("workshops/workshop-03/01_prepare_ts.R")
```

It should print `Clean time-series data saved: 240 rows x 7 columns.`

## Teaching notes & common errors

- **`dplyr::lag()` vs `stats::lag()`:** always write `dplyr::lag()` inside `mutate()` when lagging tibble columns.
- **`ur.kpss()@cval` is a matrix:** index `kpss@cval[1, "5pct"]` (not `kpss@cval["5pct"]`, which silently returns `NA`).
- **Single-month `window()` arithmetic:** wrap in `as.numeric(window(...))` before subtracting or dividing to avoid `non-intersecting series` warnings.
- **Default `ur.df()` lag count:** `ur.df()` defaults to `lags = 1`. Always specify `lags = 12, selectlags = "AIC"` on monthly data.
- **Optional `tseries` package:** `tseries::adf.test()` and `tseries::kpss.test()` are simpler wrappers if you prefer p-values, while `urca` gives exact control over trend, drift, and lag selection.

## Portfolio deliverable

Copy `report.qmd`, change the author, add either the `co2` chronological holdout forecast comparison (`exercises.qmd` 5.1) or a sensitivity check on your own monthly macro series, and render a reproducible HTML report.
