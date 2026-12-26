# Workshop 3 glossary: jargon → plain words → our data

Each term in everyday words, with the exact place you see it in Workshop 3 or the Capstone project.

## Time-series basics & logs

| Term | In plain words | In our data |
|---|---|---|
| **Time series** | Numbers recorded in time order, where the order carries the story. | `AirPassengers` (144 months), `macro_stress_ts.csv` (240 months). |
| **Lag** | The value from an earlier period (`t - 1`, `t - 12`). | `stress_lag1` = last month's stress score. |
| **Autocorrelation (ACF)** | How strongly this month resembles earlier months. | `AirPassengers` lag-1 correlation is `0.948` (drops to `0.034` if shuffled!). |
| **PACF** | Direct link with lag `k` after removing the lags in between. | `macro_ts$stress` spikes at lag 1 (`0.907`), then stops — classic AR(1). |
| **Log transformation** | Turns percentage growth into even steps when swings grow with the level. | `log(AirPassengers)` keeps yearly swings steady (`0.35` to `0.47`). Never log `stress` (has negatives!). |

## Splitting a series (Decomposition)

| Term | In plain words | In our data |
|---|---|---|
| **Trend** | The slow, long-run direction. | Computed with a 12-month centred average inside `decompose()`. |
| **Seasonality** | A repeating calendar pattern every year. | Airline travel peaks in July (`+23.5%`) and dips in November (`-19.4%`). |
| **Remainder** | What is left after removing trend and season — the surprises and noise. | `log(Y) - Trend - Seasonal`. |
| **Seasonally adjusted** | The series with the predictable calendar pattern stripped out. | Sep → Oct 1960: raw drops `-9.3%`, adjusted actually grows `+4.4%`. |
| **STL** | A smoother, more flexible alternative to `decompose()`. | `stl(log_passengers, s.window = "periodic")`. |

## Stability (Stationarity) & differencing

| Term | In plain words | In our data |
|---|---|---|
| **Stationarity** | The series looks roughly the same in the first half and second half. | `nottem` and `DAX` daily returns stay stable; `DAX` level does not. |
| **Random walk (unit root)** | Every shock sticks permanently; the series wanders with no normal level. | `DAX` closing prices (mean nearly doubles, SD nearly 5× across halves). |
| **First difference (Δ)** | This period minus last period. Removes a trend or random walk. | `diff(log(dax_level))` turns wandering prices into daily returns. |
| **Seasonal difference (Δ₁₂)** | This month minus the same month last year. Removes the yearly cycle. | Removes the repeating spikes at lags 12 and 24 in `AirPassengers`. |
| **ADF test** | Asks: *"Is it non-stationary?"* Stat **below** 5% CV → stationary. | On `log(AP)`, `lags = 1` falsely says `-7.00`; proper `lags = 12` says `-1.53`. |
| **KPSS test** | Opposite question: *"Is it stationary?"* Stat **above** 5% CV → non-stationary. | `DAX` level = `3.698 > 0.146` (not stationary); returns = `0.434 <= 0.463`. |
| **Over-differencing** | Differencing again after a series is already stable — just adds noise. | Extra `diff()` on `DAX` returns inflates SD from `1.03` to `1.46`. |

## Regression pitfalls & forecasting

| Term | In plain words | In our data |
|---|---|---|
| **Spurious regression** | Two unrelated wandering series look "significant" by pure luck. | Random walks: `R² = 0.407`, `t = -12.8` (84.6% false alarm rate!). |
| **Serial correlation** | Regression errors resemble last month's errors. | `growth ~ stress` residual lag-1 correlation is `0.653`. |
| **HAC (Newey-West) SEs** | Honest error bars adjusted for correlated months. | Keeps slope `-0.438` the same; widens SE `1.79×` (`0.0416 → 0.0743`). |
| **AR(p)** | Today remembers past *values* (shocks fade smoothly). | `macro_ts$stress` fits `AR(1)` with `0.91` carryover. |
| **MA(q)** | Today remembers past *shocks* (echoes stop after `q` months). | Simulated `MA(1)` ACF stops right after lag 1. |
| **ARIMA** | Combines AR memory, differencing, and MA shock memory. | Airline model `ARIMA(0,1,1)(0,1,1)[12]` on `log(AirPassengers)`. |
| **Ljung-Box test** | Checks if residuals still hide a pattern (`p > 0.05` = clean noise). | Airline model passes (`p = 0.233`). |
| **Innovation (surprise)** | The jump a model could *not* predict from last month. | Pinpoints exact shock months (`|surprise_z| > 2.0` flags 9 months). |
| **Chronological holdout** | Train on earlier dates, test strictly on later dates — never shuffle! | `co2` exercise: train 1959–1995, test 1996–1997. |
| **Volatility clustering** | Calm stretches and wild stretches bunch together. | Visible in `DAX` daily returns. |
