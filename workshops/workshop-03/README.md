# Workshop 3: Time Series Analysis in R

**Course:** BINF 901 Advanced Data Analysis · **Lecture links:** Time Series I & Serial Correlation · **Capstone link:** Phases 1–3 (stationarity checks, persistence, and AR(1) shock surprises)

## What you will be able to do afterwards

1. Explain why row order is information, and check for clean monthly spacing with `stopifnot()`.
2. Decide when to take logs (growing percentage swings) and when **not** to (`stress`, temperatures, rates).
3. Split a series into trend, season, and remainder (`decompose()`, `stl()`) and compare seasonally adjusted months.
4. Check stationarity using halves checks, ACF plots, ADF (`ur.df(..., lags = 12)`), and KPSS (opposite questions!).
5. Difference properly without over-differencing.
6. Spot spurious regressions between unrelated random walks and compute Newey-West HAC standard errors.
7. Fit ARIMA models, test white-noise residuals (`Box.test()`), evaluate forecasts on a chronological holdout, and spot unexpected shocks using AR(1) innovations.

## How to use this workshop

Before running a tricky block, pause and guess what will happen. Change one setting (like `lags = 1` vs `lags = 12` or random vs chronological splits) to see *why* each rule matters, then try the workflow yourself in `exercises.qmd`.

## Files in this folder

| File | What it is | Who uses it |
|---|---|---|
| `01_prepare_ts.R` | Short pipeline step: raw CSV → clean dated data with checks | Everyone; sourced by other files |
| `workshop-03-walkthrough.R` | Main teaching script, written step by step with plain-English function notes | Live session |
| `exercises.qmd` | Guided practice, a short bug-spotting snippet, and an independent forecast task | Students |
| `solutions.qmd` | Worked answers | Students, after trying |
| `report.qmd` | Reproducible portfolio report template (Quarto) | Deliverable model |
| `glossary.md` | Every technical term → plain words → our data | Reference |

## Datasets

- `data/raw/macro_stress_ts.csv`: 240 simulated monthly observations (`2006-01` to `2025-12`) of `stress` and `growth`.
- Four built-in R series: `AirPassengers`, `co2`, `nottem`, and `EuStockMarkets[, "DAX"]`. See `data/README.md` and `data/metadata/workshop-03/macro_stress_ts_dictionary.csv`.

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

- **`dplyr::lag()` vs `stats::lag()`:** always write `dplyr::lag()` inside `mutate()`.
- **`ur.kpss()@cval` is a table:** index `[1, "5pct"]` (not `["5pct"]`, which returns `NA`).
- **Single-month `window()` math:** wrap in `as.numeric(window(...))` before subtracting or dividing.
- **Default `ur.df()` lags:** always pass `lags = 12, selectlags = "AIC"` on monthly data so seasonal swings aren't misread.

## Portfolio deliverable

Copy `report.qmd`, change the author, add either the `co2` chronological holdout forecast (`exercises.qmd` 5.1) or a sensitivity check on your own monthly macro series, and render a reproducible HTML report.
