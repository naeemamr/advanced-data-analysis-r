# Workshop 3 glossary: jargon → plain words → our data

Each term: the scientific word, what it means in everyday language, and where you meet it in Workshop 3 or the Capstone project.

## Time-Series Structure & Transformations

| Term | In plain words | In our data |
|---|---|---|
| **Time series** | Measurements recorded in time order, where order carries meaning. | `AirPassengers` (144 months), `macro_stress_ts.csv` (240 months). |
| **Lag** | The value from an earlier period (`t - 1`, `t - 12`). | `stress_lag1` = last month's stress index. |
| **Autocorrelation (ACF)** | Correlation of a series with its own past values at lag `k`. | `AirPassengers` lag-1 ACF is **0.948** (drops to **0.034** if shuffled!). |
| **PACF** | Direct correlation with lag `k` after stripping out intermediate lags `1..k-1`. | `macro_ts$stress` PACF spikes at lag 1 (`0.907`) then cuts off — AR(1) signature. |
| **Log transformation** | Turns multiplicative growth (% swings) into constant additive steps. | `log(AirPassengers)` stabilizes yearly swing (`0.35` vs `0.47`). Never log `stress` (has negatives!). |

## Decomposition & Seasonal Adjustment

| Term | In plain words | In our data |
|---|---|---|
| **Trend** | The slow, long-run direction of a series. | Computed via a centred 12-month moving average (`decompose()`). |
| **Seasonality** | A repeating calendar pattern (same ups and downs every year). | Airline passengers: July `+23.5%`, November `-19.4%`. |
| **Remainder** | What is left after removing trend and season — the surprises and noise. | `log(Y) - Trend - Seasonal`. |
| **Classical decomposition** | Splits a series using simple moving averages and monthly means. | `decompose(log(AirPassengers), type = "additive")`. |
| **STL** | A more flexible, outlier-robust decomposition smoother. | `stl(log(AirPassengers), s.window = "periodic")`. |
| **Seasonally adjusted (SA)** | The series with the predictable calendar pattern stripped out. | Sep→Oct 1960 `AirPassengers`: raw `-9.3%`, SA **`+4.4%`**. |

## Stationarity & Differencing

| Term | In plain words | In our data |
|---|---|---|
| **Stationarity** | The series behaves the same way over time (stable mean, variance, ACF). | `nottem` and `DAX` daily returns look alike in both halves. |
| **Random walk / unit root** | Shocks accumulate permanently; there is no normal level to return to. | `DAX` closing level (mean doubles, SD nearly quintuples across halves). |
| **First difference (Δ)** | This period minus last period (`Y_t - Y_{t-1}`). Removes trend / unit root. | `diff(log(DAX))` turns wandering prices into stationary returns. |
| **Seasonal difference (Δ₁₂)** | This month minus the same month last year (`Y_t - Y_{t-12}`). Removes season. | Removes the spikes at lags 12 and 24 in `AirPassengers`. |
| **ADF test** | Null hypothesis: **non-stationary** (unit root). Stat more negative than CV → stationary. | On `log(AP)`, `lags = 1` falsely gives `-7.00`; proper `lags = 12` gives `-1.53`. |
| **KPSS test** | Null hypothesis: **stationary** (opposite of ADF!). Stat *above* CV → non-stationary. | `DAX` level KPSS = `3.698 > 0.146` (non-stationary); returns `0.434 <= 0.463`. |
| **Over-differencing** | Taking an extra difference after the series is already stationary — adds noise. | Differencing `DAX` returns inflates SD! |

## Dynamic Regression & Inference

| Term | In plain words | In our data |
|---|---|---|
| **Spurious regression** | Two unrelated trending/wandering series look strongly related by pure coincidence. | `seed = 303` independent random walks: `R² = 0.407`, `t = -12.79` (84.6% false positive rate!). |
| **Serial correlation** | Regression residuals resemble last month's residuals. | `growth ~ stress` residual lag-1 ACF is **0.653**. |
| **HAC / Newey-West SEs** | Standard errors adjusted for heteroskedasticity *and* autocorrelation across nearby months. | Keeps slope `-0.438` identical; widens SE **1.79×** (`0.0416 → 0.0743`). |

## Forecasting & Shock Detection

| Term | In plain words | In our data |
|---|---|---|
| **AR(p)** | Today depends on its own past `p` *values*; shocks fade smoothly. | `macro_ts$stress` fits `AR(1)` with `φ ≈ 0.91`. |
| **MA(q)** | Today depends on the past `q` *shocks*; echoes stop after `q` periods. | Simulated `MA(1)` ACF cuts off cleanly after lag 1. |
| **ARIMA(p,d,q)** | Combines AR memory, `d` differences, and MA shock memory (plus seasonal terms). | Airline model `ARIMA(0,1,1)(0,1,1)[12]` on `log(AirPassengers)`. |
| **Ljung-Box test** | Checks whether model residuals still contain leftover autocorrelation (`p > 0.05` = good). | Airline residuals: `p = 0.233` (behave like white noise). |
| **Innovation / surprise** | What the model could *not* predict this month (`residual`). | Standardised AR(1) innovations isolate the exact shock month (Capstone Phase 3). |
| **Chronological holdout** | Train on earlier dates, test strictly on later dates (never shuffle!). | `co2` exercise: train 1959–1995, test 1996–1997. |
| **Volatility clustering** | Calm stretches and wild stretches bunch together even when mean is constant. | Visible in `DAX` daily returns (`100 * diff(log(DAX))`). |
