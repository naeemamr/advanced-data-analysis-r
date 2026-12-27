# =============================================================================
#  WORKSHOP 3 — TIME SERIES ANALYSIS IN R
#  BINF 901 Advanced Data Analysis · GIU · Winter 2026
#
#  Datasets : Built-in R series (AirPassengers, co2, nottem, DAX)
#             + data/processed/workshop-03/macro_stress_clean.rds (240 months)
# =============================================================================
#
#  HOW TO RUN THIS SCRIPT
#  ----------------------
#  * Run ONE line at a time: Ctrl + Enter (Mac: Cmd + Return).
#  * Clickable outline in RStudio: Ctrl + Shift + O (Mac: Cmd + Shift + O).
#  * Every section starts with "WHY THIS STEP" so you see the reason before
#    the code. Every new R function is explained right where it first appears.
# =============================================================================


# ---- 0. Packages, helpers, and data -----------------------------------------
library(tidyverse)   # data cleaning, tables (tibbles), and ggplot2 charts
library(here)        # builds file paths starting from the project folder
library(forecast)    # Arima(), auto.arima(), ndiffs(), nsdiffs(), snaive()
library(urca)        # ur.df() and ur.kpss() stationarity tests
library(sandwich)    # NeweyWest() for autocorrelation-safe standard errors
library(lmtest)      # coeftest() to display regression tests with HAC SEs
library(broom)       # tidy() to print regression results as a neat table

# Note: dplyr::lag() and stats::lag() share a name, so we write dplyr::lag()
# whenever we lag a column inside mutate().

theme_set(theme_minimal(base_size = 12))

clean_file <- here("data", "processed", "workshop-03", "macro_stress_clean.rds")
if (!file.exists(clean_file)) {
  source(here("workshops", "workshop-03", "01_prepare_ts.R"))
}
macro_ts <- readRDS(clean_file)

# Helper 1: turn a monthly R time-series object into a table with real Dates.
ts_to_table <- function(series, value_name = "value") {
  first_date <- make_date(start(series)[1], start(series)[2], 1)
  tibble(
    date = seq.Date(first_date, by = "month", length.out = length(series)),
    !!value_name := as.numeric(series)
  )
}

# Helper 2: run ADF and KPSS side by side and print a readable verdict.
#   ADF  asks: "Is it non-stationary?" -> stat BELOW 5% cv means STATIONARY.
#   KPSS asks: "Is it stationary?"     -> stat ABOVE 5% cv means NON-STATIONARY.
# Note: @cval is a 1x4 table, so always read [1, "5pct"] (not ["5pct"]).
check_stationarity <- function(values, label,
                               adf_type = "drift",
                               kpss_type = "mu",
                               max_lags = 12) {
  # FUNCTION: ur.df() runs the Augmented Dickey-Fuller test (set lags = 12
  #           for monthly data so it captures the yearly cycle).
  adf_test <- ur.df(values, type = adf_type, lags = max_lags, selectlags = "AIC")
  # FUNCTION: ur.kpss() runs the KPSS stationarity test (opposite question!).
  kpss_test <- ur.kpss(values, type = kpss_type)

  adf_stat <- as.numeric(adf_test@teststat[1, 1])
  adf_cv <- as.numeric(adf_test@cval[1, "5pct"])
  kpss_stat <- as.numeric(kpss_test@teststat)
  kpss_cv <- as.numeric(kpss_test@cval[1, "5pct"])

  adf_stationary <- adf_stat < adf_cv
  kpss_stationary <- kpss_stat <= kpss_cv

  verdict <- if (adf_stationary && kpss_stationary) {
    "Both say stationary"
  } else if (!adf_stationary && !kpss_stationary) {
    "Both say non-stationary"
  } else {
    "Tests disagree - look at ACF"
  }

  tibble(
    series = label,
    adf_stat = round(adf_stat, 2),
    adf_5pct = round(adf_cv, 2),
    kpss_stat = round(kpss_stat, 3),
    kpss_5pct = round(kpss_cv, 3),
    verdict = verdict
  )
}

glimpse(macro_ts)


# ---- 1. Why order matters: shuffling destroys a time series -----------------
# WHY THIS STEP:
#   In Workshop 2, shuffling 100 customer rows changed nothing. With monthly
#   data, the ORDER of the rows IS the story (trend, season, and memory).

passengers <- AirPassengers

# Pause and guess: if we randomly shuffle all 144 months, will the mean and
# SD change? What will happen to the correlation with the previous month?
set.seed(901)
passengers_shuffled <- sample(as.numeric(passengers))

stopifnot(
  "shuffle keeps mean identical" = isTRUE(all.equal(mean(passengers), mean(passengers_shuffled))),
  "shuffle keeps SD identical"   = isTRUE(all.equal(sd(passengers), sd(passengers_shuffled)))
)

# AUTOCORRELATION (ACF): how strongly a month resembles earlier months.
# FUNCTION: acf(..., plot = FALSE)$acf[2] gets the lag-1 correlation
#           (position [1] is always lag 0, which is 1.0).
tibble(
  version = c("Original time order", "Shuffled order"),
  mean = round(c(mean(passengers), mean(passengers_shuffled)), 2),
  sd = round(c(sd(passengers), sd(passengers_shuffled)), 2),
  corr_with_last_month = round(c(
    acf(passengers, plot = FALSE)$acf[2],
    acf(passengers_shuffled, plot = FALSE)$acf[2]
  ), 3)
)

shuffle_plot_data <- bind_rows(
  tibble(month_num = 1:144, value = as.numeric(passengers), version = "1. Original order"),
  tibble(month_num = 1:144, value = passengers_shuffled,    version = "2. Shuffled (same mean & SD!)")
)

ggplot(shuffle_plot_data, aes(month_num, value)) +
  geom_line(colour = "steelblue", linewidth = 0.7) +
  facet_wrap(~version, ncol = 1) +
  labs(
    title = "Shuffling keeps mean and SD — and erases every time pattern",
    subtitle = "Correlation with last month drops from 0.948 to 0.034",
    x = "Month number (1-144)", y = "Passengers (thousands)"
  )


# ---- 2. Plot first, then decide whether to take logs ------------------------
# WHY THIS STEP:
#   When a series grows, its yearly ups and downs often grow too. Taking
#   logs turns percentage growth into even, steady steps so our tools work
#   properly.

log_passengers <- log(passengers)

# FUNCTION: window() slices out a date range from a time-series object.
# Always wrap single-value window() results in as.numeric() before doing math!
raw_range_1949 <- diff(range(as.numeric(window(passengers,     c(1949, 1), c(1949, 12)))))
raw_range_1960 <- diff(range(as.numeric(window(passengers,     c(1960, 1), c(1960, 12)))))
log_range_1949 <- diff(range(as.numeric(window(log_passengers, c(1949, 1), c(1949, 12)))))
log_range_1960 <- diff(range(as.numeric(window(log_passengers, c(1960, 1), c(1960, 12)))))

tibble(
  scale = c("Raw thousands", "Log scale"),
  swing_1949 = round(c(raw_range_1949, log_range_1949), 3),
  swing_1960 = round(c(raw_range_1960, log_range_1960), 3),
  times_bigger = round(c(raw_range_1960 / raw_range_1949,
                         log_range_1960 / log_range_1949), 2)
)
# Raw swing grows 5.3x (44 -> 232); log swing stays nearly flat (0.35 -> 0.47).

scale_plot_data <- bind_rows(
  ts_to_table(passengers, "value")     |> mutate(scale = "1. Raw passengers (swing grows)"),
  ts_to_table(log_passengers, "value") |> mutate(scale = "2. Log passengers (steady % swing)")
)

ggplot(scale_plot_data, aes(date, value)) +
  geom_line(colour = "steelblue", linewidth = 0.75) +
  facet_wrap(~scale, ncol = 1, scales = "free_y") +
  labs(title = "Logs stabilise swings that grow with the level", x = NULL, y = NULL)

# Try breaking it: never take logs of zero or negative numbers!
bad_log_stress <- suppressWarnings(log(macro_ts$stress))
cat("Rows <= 0 in macro_ts$stress:", sum(macro_ts$stress <= 0), "of", nrow(macro_ts), "\n")
cat("NaNs created by log(stress) :", sum(is.nan(bad_log_stress)), "\n")


# ---- 3. Split trend, season, and surprises (Decomposition) ------------------
# WHY THIS STEP:
#   A raw monthly chart mixes three things together: the slow long-run path
#   (trend), the repeating calendar pattern (season), and the leftover
#   surprises (remainder). Splitting them stops us from misreading a normal
#   quiet month as a crisis.

# FUNCTION: decompose() splits a series with moving averages and monthly means.
passengers_decomp <- decompose(log_passengers, type = "additive")
# type = "additive" (Trend + Season + Remainder): use when seasonal swings
# stay the same height over time (which log() just fixed for us!).
# (Use "multiplicative" on raw data when swings grow with the trend.)

# First 6 and last 6 trend values are NA because a 12-month centred average
# for any given month, it averages the 6 months before it and the 6 months after it.
cat("Missing trend values -> start:", sum(is.na(head(passengers_decomp$trend, 12))),
    "| end:", sum(is.na(tail(passengers_decomp$trend, 12))), "\n")

# Convert monthly seasonal effects from log points to exact % vs average month.
monthly_season_table <- tibble(
  month = month.abb,
  percent_vs_average = round(100 * (exp(passengers_decomp$figure) - 1), 1)
)
print(monthly_season_table, n = 12)
# July is +23.5% above average; November is -19.4% below average!

# Compare 3 built-in R series: which part dominates each?
decomp_summary <- function(series, name) {
  d <- decompose(series, type = "additive")
  tibble(
    series = name,
    trend_change = round(diff(range(d$trend, na.rm = TRUE)), 2),
    seasonal_swing = round(diff(range(d$seasonal, na.rm = TRUE)), 2),
    surprise_sd = round(sd(d$random, na.rm = TRUE), 3)
  )
}

bind_rows(
  decomp_summary(log_passengers, "log(AirPassengers)"),
  decomp_summary(co2, "co2 (Mauna Loa ppm)"),
  decomp_summary(nottem, "nottem (Nottingham F)")
)

# FUNCTION: stl() is a smoother, more flexible alternative to decompose().
plot(stl(log_passengers, s.window = "periodic"),
     main = "STL decomposition of log(AirPassengers)")

# Pause and guess: from Sep 1960 to Oct 1960, raw passengers fell from 508
# to 461 (-9.3%). Did underlying travel demand actually drop?
passengers_adjusted <- exp(log_passengers - passengers_decomp$seasonal)

sep_raw <- as.numeric(window(passengers,          c(1960, 9), c(1960, 9)))
oct_raw <- as.numeric(window(passengers,          c(1960, 10), c(1960, 10)))
sep_adj <- as.numeric(window(passengers_adjusted, c(1960, 9), c(1960, 9)))
oct_adj <- as.numeric(window(passengers_adjusted, c(1960, 10), c(1960, 10)))

tibble(
  measure = c("Raw passengers", "Seasonally adjusted"),
  sep_1960 = round(c(sep_raw, sep_adj), 1),
  oct_1960 = round(c(oct_raw, oct_adj), 1),
  percent_change = round(100 * c(oct_raw / sep_raw - 1, oct_adj / sep_adj - 1), 1)
)
# Raw says -9.3%; seasonally adjusted says demand actually GREW +4.4%!

adjusted_plot_data <- left_join(
  ts_to_table(passengers, "Raw"),
  ts_to_table(passengers_adjusted, "Seasonally adjusted"),
  by = "date"
) |>
  filter(date >= as.Date("1958-01-01")) |>
  pivot_longer(-date, names_to = "series", values_to = "value")

ggplot(adjusted_plot_data, aes(date, value, colour = series)) +
  geom_line(linewidth = 0.9) +
  labs(
    title = "Compare seasonally adjusted months, not raw autumn dips",
    subtitle = "Sep -> Oct 1960: raw -9.3%, seasonally adjusted +4.4%",
    x = NULL, y = "Passengers (thousands)", colour = NULL
  ) +
  theme(legend.position = "bottom")


# ---- 4. Is the series stable enough to model? (Stationarity) ----------------
# WHY THIS STEP:
#   Most time-series models learn from the past to predict the future. If a
#   series keeps drifting upward (a trend or random walk), the past is a poor
#   guide. A STATIONARY series looks roughly the same in both halves.

dax_level <- as.numeric(EuStockMarkets[, "DAX"])
# FUNCTION: diff() subtracts the previous value (turns prices into changes).
dax_daily_returns <- 100 * diff(log(dax_level))

# Simple visual check: compare the first half vs the second half.
compare_halves <- function(values, name) {
  half <- floor(length(values) / 2)
  tibble(
    series = name,
    mean_first_half = round(mean(values[1:half]), 2),
    mean_second_half = round(mean(values[(half + 1):length(values)]), 2),
    sd_first_half = round(sd(values[1:half]), 2),
    sd_second_half = round(sd(values[(half + 1):length(values)]), 2)
  )
}

bind_rows(
  compare_halves(as.numeric(nottem), "nottem temperature"),
  compare_halves(dax_level, "DAX closing level"),
  compare_halves(dax_daily_returns, "DAX daily returns (%)")
)
# Stack all 4 series into one plot so you can compare sloped vs. flat
stationarity_plots <- bind_rows(
  tibble(t = seq_along(dax_level), value = dax_level, series = "1. DAX level -> trend / tau"),
  tibble(t = seq_along(dax_daily_returns), value = dax_daily_returns, series = "2. DAX daily returns (%) -> drift / mu"),
  tibble(t = seq_along(log_passengers), value = as.numeric(log_passengers), series = "3. log(AirPassengers) -> trend / tau"),
  tibble(t = seq_along(diff(diff(log_passengers, 12))), value = as.numeric(diff(diff(log_passengers, 12))), series = "4. diff + diff12 log(AP) -> drift / mu")
)

ggplot(stationarity_plots, aes(t, value)) +
  geom_line(colour = "steelblue", linewidth = 0.6) +
  facet_wrap(~series, ncol = 1, scales = "free_y") +
  labs(title = "Sloped = trend/tau  |  Flat around 0 = drift/mu", x = NULL, y = NULL)

# DAX level wanders (mean almost doubles, SD nearly 5x -> random walk).
# DAX daily returns hover near zero (stationary mean, though swings cluster).

# Run BOTH ADF and KPSS on key series and their differences.
bind_rows(
  check_stationarity(dax_level, "DAX level", "trend", "tau"),
  check_stationarity(dax_daily_returns, "DAX daily returns (%)", "drift", "mu"),
  check_stationarity(as.numeric(log_passengers), "log(AirPassengers)", "trend", "tau"),
  check_stationarity(as.numeric(diff(log_passengers)), "diff(log(AP))", "drift", "mu"),
  check_stationarity(as.numeric(diff(log_passengers, 12)), "diff12(log(AP))", "drift", "mu"),
  check_stationarity(as.numeric(diff(diff(log_passengers, 12))), "diff + diff12 log(AP)", "drift", "mu")
)

# FUNCTION: ndiffs() / nsdiffs() suggest how many regular and seasonal
#           differences to take before modelling.
cat("Suggested differences for log(AP) -> regular:", ndiffs(log_passengers),
    "| seasonal:", nsdiffs(log_passengers), "\n")

# Try breaking it: ur.df() defaults to lags = 1! On monthly seasonal data,
# that tricks ADF into calling a trending series "stationary".
adf_default_lag1 <- ur.df(as.numeric(log_passengers), type = "trend", lags = 1)
adf_proper_lag12 <- ur.df(as.numeric(log_passengers), type = "trend", lags = 12, selectlags = "AIC")

tibble(
  setting = c("lags = 1 (default trap!)", "lags = 12, AIC (correct)"),
  adf_stat = round(c(adf_default_lag1@teststat[1, 1], adf_proper_lag12@teststat[1, 1]), 2),
  cv_5pct = round(c(adf_default_lag1@cval[1, "5pct"], adf_proper_lag12@cval[1, "5pct"]), 2)
)

# Watch the ACF bars settle inside the blue bands after both differences:
# Save current layout and split the Plots pane into 1 row x 3 columns
old_par <- par(mfrow = c(1, 3))

# Jul 1950: "How many people flew in Jul 1950?" (trend + summer peak still there -> slow fade)
acf(log_passengers, lag.max = 36, main = "log(AP): slow fade")

# Jul 1950 - Jun 1950: "How much bigger was July than June?" (trend gone, but summer jump repeats every 12 mos)
acf(diff(log_passengers), lag.max = 36, main = "diff: spikes at 12, 24")

# (Jul 1950 - Jul 1949) - (Jun 1950 - Jun 1949): "Was July's yearly growth bigger than June's?" (both gone -> stable!)
acf(diff(diff(log_passengers, 12)), lag.max = 36, main = "diff + diff12: stable")

# Reset the Plots pane back to the normal 1-chart layout
par(old_par)


# ---- 5. Spurious regression & honest standard errors (HAC) ------------------
# WHY THIS STEP:
#   What happens if you ignore stationarity and regress two unrelated
#   wandering series? They can look massively significant by pure coincidence!

# Pause and guess: two completely independent random walks (no link at all).
# What R-squared and t-statistic do you expect from lm(walk_y ~ walk_x)?
set.seed(303)
walk_x <- cumsum(rnorm(240))
walk_y <- cumsum(rnorm(240))

reg_levels <- lm(walk_y ~ walk_x)
reg_differences <- lm(diff(walk_y) ~ diff(walk_x))

tibble(
  model = c("Levels (trap!)", "First differences (fixed)"),
  r_squared = round(c(summary(reg_levels)$r.squared,
                      summary(reg_differences)$r.squared), 3),
  t_stat = round(c(summary(reg_levels)$coefficients[2, 3],
                   summary(reg_differences)$coefficients[2, 3]), 2),
  p_value = signif(c(summary(reg_levels)$coefficients[2, 4],
                     summary(reg_differences)$coefficients[2, 4]), 3),
  resid_corr_lag1 = round(c(acf(resid(reg_levels), plot = FALSE)$acf[2],
                            acf(resid(reg_differences), plot = FALSE)$acf[2]), 3)
)

# Proof across 500 random unrelated pairs:
set.seed(901)
p_levels <- c()
p_diffs <- c()
for (i in 1:500) {
  x <- cumsum(rnorm(240))
  y <- cumsum(rnorm(240))
  p_levels[i] <- summary(lm(y ~ x))$coefficients[2, 4]
  p_diffs[i]  <- summary(lm(diff(y) ~ diff(x)))$coefficients[2, 4]
}
cat(sprintf("False alarm rate (p < 0.05): levels = %.1f%% | differenced = %.1f%%\n",
            100 * mean(p_levels < 0.05), 100 * mean(p_diffs < 0.05)))

# Now a REAL monthly regression: activity growth on the stress index.
reg_growth_stress <- lm(growth ~ stress, data = macro_ts)
cat("Residual correlation with last month:",
    round(acf(resid(reg_growth_stress), plot = FALSE)$acf[2], 3), "\n")

# Because months remember last month, 240 rows give less independent info than
# 240 customers. Classical SEs claim too much certainty!
# FUNCTION: NeweyWest() adjusts standard errors for autocorrelation across months.
# FUNCTION: coeftest() prints the regression using those adjusted SEs.
hac_growth_stress <- coeftest(
  reg_growth_stress,
  vcov = NeweyWest(reg_growth_stress, lag = 12, prewhite = FALSE)
)

tibble(
  method = c("Classical SE (too narrow)", "Newey-West HAC SE (lag 12)"),
  slope = round(c(coef(reg_growth_stress)[2], hac_growth_stress[2, 1]), 3),
  se = round(c(summary(reg_growth_stress)$coefficients[2, 2], hac_growth_stress[2, 2]), 4),
  t_stat = round(c(summary(reg_growth_stress)$coefficients[2, 3], hac_growth_stress[2, 3]), 2)
)
# Notice: the slope (-0.438) stays identical; only the SE grows 1.79x wider!


# ---- 6. AR, MA, and ARIMA: forecasting with past memory ---------------------
# WHY THIS STEP:
#   Once a series is stationary, what is left to model is its MEMORY:
#     * AR (autoregressive): today depends on past VALUES (shocks fade slowly).
#     * MA (moving average): today depends on past SHOCKS (echoes stop fast).
#   PACF helps tell them apart: it measures the DIRECT link to lag k after
#   removing the lags in between.

set.seed(901)
example_ar1 <- arima.sim(list(ar = 0.7), n = 300)
example_ma1 <- arima.sim(list(ma = 0.6), n = 300)

# FUNCTION: pacf() calculates partial autocorrelations (direct link at each lag).
tibble(
  lag = 1:4,
  ar1_acf  = round(as.numeric(acf(example_ar1, plot = FALSE)$acf[2:5]), 2),
  ar1_pacf = round(as.numeric(pacf(example_ar1, plot = FALSE)$acf[1:4]), 2),
  ma1_acf  = round(as.numeric(acf(example_ma1, plot = FALSE)$acf[2:5]), 2),
  ma1_pacf = round(as.numeric(pacf(example_ma1, plot = FALSE)$acf[1:4]), 2)
)
# AR(1): ACF fades slowly, PACF cuts off after lag 1.
# MA(1): ACF cuts off after lag 1, PACF fades.

# Classic "Airline model": 1 regular diff, 1 seasonal diff, 1 MA, 1 seasonal MA.
# FUNCTION: Arima() fits an ARIMA(p, d, q)(P, D, Q)[m] model.
airline_model <- Arima(log_passengers, order = c(0, 1, 1), seasonal = c(0, 1, 1))
summary(airline_model)

# Check whether any leftover pattern remains in the residuals.
# FUNCTION: Box.test(..., type = "Ljung-Box") checks if residuals look like
#           random noise. p > 0.05 means "good, nothing predictable left".
ljung_box_check <- Box.test(
  residuals(airline_model), lag = 24, type = "Ljung-Box", fitdf = 2
)
cat("Ljung-Box p-value:", round(ljung_box_check$p.value, 3), "\n")
stopifnot("Airline residuals look like white noise" = ljung_box_check$p.value > 0.05)

# FUNCTION: forecast(model, h = 24) predicts the next 24 months with ranges.
airline_forecast <- forecast(airline_model, h = 24)

forecast_table <- tibble(
  date = seq.Date(as.Date("1961-01-01"), by = "month", length.out = 24),
  expected = exp(as.numeric(airline_forecast$mean)),
  low_80 = exp(as.numeric(airline_forecast$lower[, 1])),
  high_80 = exp(as.numeric(airline_forecast$upper[, 1])),
  low_95 = exp(as.numeric(airline_forecast$lower[, 2])),
  high_95 = exp(as.numeric(airline_forecast$upper[, 2]))
)

ggplot() +
  geom_line(data = ts_to_table(passengers, "passengers"),
            aes(date, passengers), colour = "grey30", linewidth = 0.7) +
  geom_ribbon(data = forecast_table, aes(date, ymin = low_95, ymax = high_95),
              fill = "steelblue", alpha = 0.20) +
  geom_ribbon(data = forecast_table, aes(date, ymin = low_80, ymax = high_80),
              fill = "steelblue", alpha = 0.35) +
  geom_line(data = forecast_table, aes(date, expected),
            colour = "steelblue", linewidth = 0.9) +
  labs(
    title = "24-month forecast for AirPassengers",
    subtitle = "Converted back from logs with exp(); bands show 80% and 95% ranges",
    x = NULL, y = "Passengers (thousands)"
  )


# ---- 7. Bridge to the Capstone: spotting surprise shocks --------------------
# WHY THIS STEP:
#   A stress index stays high for many months once a crisis starts. To spot
#   the exact MONTH a surprise hit, we fit an AR(1) model and look at the
#   INNOVATIONS (the unexpected jump this month vs what last month predicted).

bind_rows(
  check_stationarity(macro_ts$stress, "macro_ts$stress", "drift", "mu"),
  check_stationarity(macro_ts$growth, "macro_ts$growth", "drift", "mu")
)
# Real-world nuance: ADF and KPSS disagree on stress because it is very
# persistent (each month carries ~91% of last month!).

# Look at ACF and PACF of stress: classic AR(1) signature!
tibble(
  lag = 1:6,
  acf = round(as.numeric(acf(macro_ts$stress, plot = FALSE)$acf[2:7]), 3),
  pacf = round(as.numeric(pacf(macro_ts$stress, plot = FALSE)$acf[1:6]), 3)
)

# FUNCTION: auto.arima() searches for a model automatically — always compare
#           it against your own ACF/PACF judgement!
auto_stress_model <- auto.arima(macro_ts$stress)
stress_ar1_model <- Arima(macro_ts$stress, order = c(1, 0, 0))
auto_stress_model
stress_ar1_model
# Notice AR(1) actually has a LOWER AIC (341.0 vs 345.8) than auto.arima()!

# Extract each month's surprise (innovation), scaled into z-scores.
shock_table <- macro_ts |>
  mutate(surprise_z = as.numeric(scale(residuals(stress_ar1_model))))

cat("Months with |surprise_z| > 2.0:", sum(abs(shock_table$surprise_z) > 2.0), "\n")
cat("Months with |surprise_z| > 2.5:", sum(abs(shock_table$surprise_z) > 2.5), "\n")

shock_table |>
  arrange(desc(abs(surprise_z))) |>
  select(month_date, stress, surprise_z) |>
  head(6)

shock_plot_data <- shock_table |>
  select(month_date, stress, surprise_z) |>
  pivot_longer(-month_date, names_to = "metric", values_to = "value") |>
  mutate(metric = factor(
    metric,
    levels = c("stress", "surprise_z"),
    labels = c("1. Stress level (stays elevated for months)",
               "2. AR(1) surprise shocks (dashed lines = +/- 2 SD)")
  ))

threshold_lines <- tibble(
  metric = factor(
    "2. AR(1) surprise shocks (dashed lines = +/- 2 SD)",
    levels = levels(shock_plot_data$metric)
  ),
  line_y = c(-2, 2)
)

ggplot(shock_plot_data, aes(month_date, value)) +
  geom_line(colour = "steelblue", linewidth = 0.65) +
  geom_hline(data = threshold_lines, aes(yintercept = line_y),
             linetype = "dashed", colour = "#B2182B") +
  facet_wrap(~metric, ncol = 1, scales = "free_y") +
  labs(
    title = "Stress levels vs unexpected monthly surprises",
    subtitle = "Levels show long crisis stretches; surprises pinpoint the shock month",
    x = NULL, y = NULL
  )
