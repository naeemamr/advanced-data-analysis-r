# =============================================================================
#  WORKSHOP 3 — TIME SERIES ANALYSIS IN R
#  BINF 901 Advanced Data Analysis · GIU · Winter 2026
#
#  Datasets : Built-in R series (AirPassengers, co2, nottem, DAX)
#             + data/processed/workshop-03/macro_stress_clean.rds (240 months)
#  Capstone : Bridges Phase 1 (stationarity audit), Phase 2 (persistence),
#             and Phase 3 (HAC inference + AR(1) innovations for shock episodes)
# =============================================================================
#
#  HOW THIS SCRIPT TEACHES CODE (READ BEFORE RUNNING)
#  --------------------------------------------------
#  Time-series code is famously easy to run and dangerously easy to get WRONG
#  without a single R error (wrong lag count, raw seasonal comparisons,
#  spurious regressions, random train/test splits, inverted KPSS readings).
#
#  Every section follows the PRIMM / Use-Modify-Create loop:
#    [PREDICT]           Pause BEFORE running. Write down your guess.
#    [RUN & INVESTIGATE] Run line by line (Ctrl+Enter / Cmd+Return) and check.
#    [MODIFY / SABOTAGE] Break one assumption on purpose to watch what shifts.
#    [AI AUDIT]          What an AI-generated script quietly gets wrong.
#    [MAKE]              Transfer the pattern to a new series on your own.
#
#  Open the clickable outline in RStudio: Ctrl+Shift+O (Mac: Cmd+Shift+O).
# =============================================================================


# ---- 0. Packages, Helpers & Clean Data --------------------------------------
# NOTE: Loading `tidyverse` masks `stats::filter()` and `stats::lag()`.
#       Loading `forecast` (via `zoo`) masks `base::as.Date()`.
#       Always call `dplyr::lag()` explicitly when lagging tibble columns.
# NOTE: `tseries` provides simpler adf.test()/kpss.test() wrappers if you
#       prefer, but `urca` gives exact control over trend, drift, and lag count.

library(tidyverse)
library(here)
library(forecast)    # Arima(), auto.arima(), ndiffs(), nsdiffs(), snaive()
library(urca)        # ur.df(), ur.kpss()
library(sandwich)    # NeweyWest()
library(lmtest)      # coeftest()
library(broom)       # tidy()

theme_set(theme_minimal(base_size = 12))

clean_file <- here("data", "processed", "workshop-03", "macro_stress_clean.rds")
if (!file.exists(clean_file)) {
  source(here("workshops", "workshop-03", "01_prepare_ts.R"))
}
macro_ts <- readRDS(clean_file)

# Helper 1: turn a monthly `ts` object into a tidy tibble with real Dates.
ts_to_tibble <- function(ts_obj, value_name = "value") {
  start_yr <- start(ts_obj)[1]
  start_mo <- start(ts_obj)[2]
  start_dt <- make_date(start_yr, start_mo, 1)
  tibble(
    date = seq.Date(start_dt, by = "month", length.out = length(ts_obj)),
    !!value_name := as.numeric(ts_obj)
  )
}

# Helper 2: run ADF and KPSS side by side safely.
# IMPORTANT: ur.kpss()@cval is a 1x4 MATRIX, so index [1, "5pct"] (not ["5pct"]).
#   ADF  H0 = unit root (non-stationary) -> stat < 5% cv means STATIONARY.
#   KPSS H0 = stationary                 -> stat > 5% cv means NON-STATIONARY.
stationarity_report <- function(x, label,
                                adf_type = "drift",
                                kpss_type = "mu",
                                max_lags = 12) {
  adf  <- ur.df(x, type = adf_type, lags = max_lags, selectlags = "AIC")
  kpss <- ur.kpss(x, type = kpss_type)

  adf_stat  <- as.numeric(adf@teststat[1, 1])
  adf_5pct  <- as.numeric(adf@cval[1, "5pct"])
  kpss_stat <- as.numeric(kpss@teststat)
  kpss_5pct <- as.numeric(kpss@cval[1, "5pct"])

  adf_ok  <- adf_stat < adf_5pct
  kpss_ok <- kpss_stat <= kpss_5pct

  combined <- if (adf_ok && kpss_ok) {
    "Both stationary"
  } else if (!adf_ok && !kpss_ok) {
    "Both non-stationary"
  } else {
    "Disagree - inspect ACF/trend"
  }

  tibble(
    series           = label,
    adf_stat         = round(adf_stat, 2),
    adf_5pct         = round(adf_5pct, 2),
    adf_verdict      = if (adf_ok) "Stationary" else "Non-stat.",
    kpss_stat        = round(kpss_stat, 3),
    kpss_5pct        = round(kpss_5pct, 3),
    kpss_verdict     = if (kpss_ok) "Stationary" else "Non-stat.",
    combined_verdict = combined
  )
}

glimpse(macro_ts)


# ---- 1. Order Is Information: The Shuffle Sabotage (PRIMM #1) ---------------
# JARGON  : "time series" & "autocorrelation (ACF)"
# PLAIN   : observations recorded in chronological order. Autocorrelation at
#           lag k is simply the correlation between this month and k months ago.
# EXAMPLE : Shuffle 100 HBAT customers and nothing breaks. Shuffle 144 months
#           of airline passengers and you destroy trend, season, and memory.

ap <- AirPassengers

# [PREDICT] -------------------------------------------------------------------
# If we randomly shuffle the 144 months of `AirPassengers`:
#   1. Will the mean and SD change?
#   2. Roughly what happens to the correlation with the previous month (lag 1)?
# -----------------------------------------------------------------------------

# [RUN & SABOTAGE] ------------------------------------------------------------
set.seed(901)
ap_shuffled <- sample(as.numeric(ap))

mean_orig <- mean(ap)
sd_orig   <- sd(ap)
mean_shuf <- mean(ap_shuffled)
sd_shuf   <- sd(ap_shuffled)

# Mean and SD stay EXACTLY identical!
stopifnot(
  "shuffle preserves mean" = isTRUE(all.equal(mean_orig, mean_shuf)),
  "shuffle preserves SD"   = isTRUE(all.equal(sd_orig, sd_shuf))
)

tibble(
  version  = c("Original (time order)", "Shuffled (order destroyed)"),
  mean     = round(c(mean_orig, mean_shuf), 2),
  sd       = round(c(sd_orig, sd_shuf), 2),
  acf_lag1 = round(c(
    acf(ap, plot = FALSE)$acf[2],
    acf(ap_shuffled, plot = FALSE)$acf[2]
  ), 3)
)

# Visualise original vs shuffled side by side.
ap_compare <- bind_rows(
  tibble(idx = seq_along(ap), value = as.numeric(ap), version = "1. Original time order"),
  tibble(idx = seq_along(ap), value = ap_shuffled,    version = "2. Shuffled (same mean & SD!)")
)

ggplot(ap_compare, aes(idx, value)) +
  geom_line(colour = "steelblue", linewidth = 0.7) +
  facet_wrap(~version, ncol = 1) +
  labs(
    title = "Shuffling keeps the mean and SD — and destroys every time pattern",
    subtitle = "Lag-1 autocorrelation collapses from 0.948 to 0.034",
    x = "Month index (1-144)", y = "Passengers (thousands)"
  )


# ---- 2. Look First, Then Take Logs (PRIMM #2) -------------------------------
# RULE: Take logs when seasonal swings or variance GROW with the level
#       (prices, sales, passengers, GDP). Never log zeros or negative values!

lap <- log(ap)

# Compare within-year swing in 1949 vs 1960 (raw vs log scale).
range_raw_1949 <- diff(range(as.numeric(window(ap,  c(1949, 1), c(1949, 12)))))
range_raw_1960 <- diff(range(as.numeric(window(ap,  c(1960, 1), c(1960, 12)))))
range_log_1949 <- diff(range(as.numeric(window(lap, c(1949, 1), c(1949, 12)))))
range_log_1960 <- diff(range(as.numeric(window(lap, c(1960, 1), c(1960, 12)))))

tibble(
  scale      = c("Raw (thousands)", "Log scale"),
  range_1949 = round(c(range_raw_1949, range_log_1949), 3),
  range_1960 = round(c(range_raw_1960, range_log_1960), 3),
  ratio_60_49 = round(c(range_raw_1960 / range_raw_1949,
                        range_log_1960 / range_log_1949), 2)
)
# Raw range grows 5.3x (44 -> 232); log range stays nearly constant (0.35 -> 0.47)!

ap_scales <- bind_rows(
  ts_to_tibble(ap, "value")  |> mutate(scale = "1. Raw passengers (swing grows)"),
  ts_to_tibble(lap, "value") |> mutate(scale = "2. log(passengers) (stable % swing)")
)

ggplot(ap_scales, aes(date, value)) +
  geom_line(colour = "steelblue", linewidth = 0.75) +
  facet_wrap(~scale, scales = "free_y", ncol = 1) +
  labs(
    title = "AirPassengers: multiplicative swings become additive on a log scale",
    x = NULL, y = NULL
  )

# [MODIFY / SABOTAGE] ---------------------------------------------------------
# What happens if you blindly call log() on a series that can be negative?
# -----------------------------------------------------------------------------
log_stress_bad <- suppressWarnings(log(macro_ts$stress))
cat("Negative/zero values in macro_ts$stress:", sum(macro_ts$stress <= 0), "of", nrow(macro_ts), "\n")
cat("NaNs created by log(macro_ts$stress)   :", sum(is.nan(log_stress_bad)), "\n")
# [AI AUDIT]: Never wrap log() inside mean(..., na.rm = TRUE) — it silently
# drops the entire left half of the distribution!


# ---- 3. Decomposition & Seasonal Adjustment (PRIMM #3) ----------------------
# JARGON  : "additive decomposition": log(Y_t) = Trend_t + Seasonal_t + Remainder_t
# PLAIN   : separate the slow long-run path (trend), the repeating calendar
#           pattern (season), and what is left over (remainder = surprises).

d_ap <- decompose(lap, type = "additive")

# Why are the first 6 and last 6 trend values NA?
# Because a centred 12-month moving average needs 6 months before and after!
cat("Leading NAs in d_ap$trend:", sum(is.na(head(d_ap$trend, 12))), "\n")
cat("Trailing NAs in d_ap$trend:", sum(is.na(tail(d_ap$trend, 12))), "\n")

# Convert monthly seasonal effects from log-points into exact % effects.
seas_tbl <- tibble(
  month    = month.abb,
  log_eff  = round(d_ap$figure, 3),
  pct_eff  = round(100 * (exp(d_ap$figure) - 1), 1)
)
print(seas_tbl, n = 12)
# July is +23.5% above an average month; November is -19.4% below!

# Compare three classic built-in R series side by side.
compare_decomp <- function(ts_obj, name) {
  dd <- decompose(ts_obj, type = "additive")
  tibble(
    series       = name,
    trend_change = round(diff(range(dd$trend, na.rm = TRUE)), 2),
    seas_swing   = round(diff(range(dd$seasonal, na.rm = TRUE)), 2),
    remainder_sd = round(sd(dd$random, na.rm = TRUE), 3)
  )
}

bind_rows(
  compare_decomp(lap,    "log(AirPassengers)"),
  compare_decomp(co2,    "co2 (Mauna Loa ppm)"),
  compare_decomp(nottem, "nottem (Nottingham F)")
)

# STL is a smoother, more flexible alternative to classical decompose().
stl_ap <- stl(lap, s.window = "periodic")
plot(stl_ap, main = "STL decomposition of log(AirPassengers)")

# [PREDICT] — THE MANAGER TRAP ------------------------------------------------
# In raw data, passengers fell from 508 in Sep 1960 to 461 in Oct 1960 (-9.3%).
# Did underlying demand actually fall from September to October?
# -----------------------------------------------------------------------------

# [RUN & INVESTIGATE] ---------------------------------------------------------
sa_ap <- exp(lap - d_ap$seasonal)

# IMPORTANT: Wrap single-month window() extractions in as.numeric() before math!
sep_raw <- as.numeric(window(ap,    c(1960, 9), c(1960, 9)))
oct_raw <- as.numeric(window(ap,    c(1960, 10), c(1960, 10)))
sep_sa  <- as.numeric(window(sa_ap, c(1960, 9), c(1960, 9)))
oct_sa  <- as.numeric(window(sa_ap, c(1960, 10), c(1960, 10)))

tibble(
  measure    = c("Raw passengers", "Seasonally adjusted"),
  sep_1960   = round(c(sep_raw, sep_sa), 1),
  oct_1960   = round(c(oct_raw, oct_sa), 1),
  pct_change = round(100 * c(oct_raw / sep_raw - 1, oct_sa / sep_sa - 1), 1)
)
# Raw looks like a -9.3% drop; seasonally adjusted demand actually GREW +4.4%!

sa_plot_df <- left_join(
  ts_to_tibble(ap, "Raw"),
  ts_to_tibble(sa_ap, "Seasonally adjusted"),
  by = "date"
) |>
  filter(date >= as.Date("1958-01-01")) |>
  pivot_longer(-date, names_to = "series", values_to = "passengers")

ggplot(sa_plot_df, aes(date, passengers, colour = series)) +
  geom_line(linewidth = 0.9) +
  labs(
    title = "Never compare neighbouring months of a raw seasonal series",
    subtitle = "Sep -> Oct 1960: raw falls -9.3%, seasonally adjusted rises +4.4%",
    x = NULL, y = "Passengers (thousands)", colour = NULL
  ) +
  theme(legend.position = "bottom")


# ---- 4. Stationarity, Halves Check, ACF & Formal Tests (PRIMM #4) -----------
# JARGON  : "stationarity" & "unit root / random walk"
# PLAIN   : a series behaves the same way over time (constant mean, constant
#           variance, constant autocorrelation pattern). Cut it in half: both
#           halves should look alike!

# 4a. Four simulated archetypes (n = 200)
set.seed(901)
n_sim <- 200
eps <- rnorm(n_sim)
arch_list <- list(
  "White noise"   = eps,
  "AR(1) phi=0.7" = as.numeric(arima.sim(list(ar = 0.7), n = n_sim, innov = eps)),
  "Trend + noise" = 0.05 * seq_len(n_sim) + eps,
  "Random walk"   = cumsum(eps)
)

halves_check <- function(x, name) {
  mid <- floor(length(x) / 2)
  h1 <- x[1:mid]
  h2 <- x[(mid + 1):length(x)]
  tibble(
    series  = name,
    mean_h1 = round(mean(h1), 2),
    mean_h2 = round(mean(h2), 2),
    sd_h1   = round(sd(h1), 2),
    sd_h2   = round(sd(h2), 2)
  )
}

bind_rows(
  imap_dfr(arch_list, halves_check),
  halves_check(as.numeric(EuStockMarkets[, "DAX"]), "DAX level"),
  halves_check(100 * diff(log(as.numeric(EuStockMarkets[, "DAX"]))), "DAX daily ret (%)")
)

# DAX level wanders (mean doubles from 1,823 to 3,238; SD quadruples!).
# DAX daily returns hover around zero (~0.03 vs ~0.11) with volatility clustering.
dax <- as.numeric(EuStockMarkets[, "DAX"])
dax_ret <- 100 * diff(log(dax))

# 4b. Formal tests: ADF vs KPSS (OPPOSITE null hypotheses!)
stat_table <- bind_rows(
  stationarity_report(dax,                        "DAX level",             "trend", "tau"),
  stationarity_report(dax_ret,                    "DAX daily ret (%)",     "drift", "mu"),
  stationarity_report(as.numeric(lap),            "log(AP) level",         "trend", "tau"),
  stationarity_report(as.numeric(diff(lap)),      "diff(log(AP))",         "drift", "mu"),
  stationarity_report(as.numeric(diff(lap, 12)),  "diff12(log(AP))",       "drift", "mu"),
  stationarity_report(as.numeric(diff(diff(lap, 12))), "diff(diff12(log(AP)))", "drift", "mu")
)
print(stat_table, width = Inf)

# Automatic differencing guidance from forecast::ndiffs / nsdiffs:
cat("ndiffs(log(AP)) [adf / kpss]:", ndiffs(lap, test = "adf"), "/", ndiffs(lap, test = "kpss"),
    "| nsdiffs(log(AP)):", nsdiffs(lap), "\n")
cat("ndiffs(DAX)     [adf / kpss]:", ndiffs(dax, test = "adf"), "/", ndiffs(dax, test = "kpss"), "\n")

# [MODIFY / SABOTAGE] — THE DEFAULT 1-LAG ADF TRAP! ---------------------------
# ur.df() defaults to lags = 1. Watch what happens on monthly seasonal log(AP)!
# -----------------------------------------------------------------------------
adf_lag1  <- ur.df(as.numeric(lap), type = "trend", lags = 1)
adf_lag12 <- ur.df(as.numeric(lap), type = "trend", lags = 12, selectlags = "AIC")

tibble(
  specification = c("lags = 1 (DEFAULT TRAP!)", "lags = 12, AIC (PROPER)"),
  adf_stat      = round(c(adf_lag1@teststat[1, 1], adf_lag12@teststat[1, 1]), 2),
  cv_5pct       = round(c(adf_lag1@cval[1, "5pct"], adf_lag12@cval[1, "5pct"]), 2),
  conclusion    = c("Falsely claims stationary!", "Correctly flags non-stationary!")
)
# [AI AUDIT]: Never run ur.df() on monthly data without setting lags = 12+!

# 4c. Visual ACF progression: levels -> first diff -> seasonal + first diff
old_par <- par(mfrow = c(1, 3))
acf(lap,                 lag.max = 36, main = "log(AP): slow fade (trend)")
acf(diff(lap),           lag.max = 36, main = "diff(log(AP)): spikes at 12, 24")
acf(diff(diff(lap, 12)), lag.max = 36, main = "diff + diff12: mostly inside bands")
par(old_par)


# ---- 5. Spurious Regression & HAC Standard Errors (PRIMM #5) ----------------
# [PREDICT] -------------------------------------------------------------------
# Suppose we generate two COMPLETELY INDEPENDENT random walks (n = 240).
# Neither knows the other exists. If we regress y ~ x in levels, what R^2 and
# t-statistic might we accidentally get?
# -----------------------------------------------------------------------------

# [RUN & INVESTIGATE] ---------------------------------------------------------
set.seed(303)
rw_x <- cumsum(rnorm(240))
rw_y <- cumsum(rnorm(240))

m_sp_lvl <- lm(rw_y ~ rw_x)
m_sp_dif <- lm(diff(rw_y) ~ diff(rw_x))

tibble(
  regression = c("Unrelated random walks: LEVELS", "Same pair: DIFFERENCED"),
  r_squared  = round(c(summary(m_sp_lvl)$r.squared, summary(m_sp_dif)$r.squared), 3),
  t_stat     = round(c(summary(m_sp_lvl)$coefficients[2, 3],
                       summary(m_sp_dif)$coefficients[2, 3]), 2),
  p_value    = signif(c(summary(m_sp_lvl)$coefficients[2, 4],
                        summary(m_sp_dif)$coefficients[2, 4]), 3),
  resid_acf1 = round(c(acf(resid(m_sp_lvl), plot = FALSE)$acf[2],
                       acf(resid(m_sp_dif), plot = FALSE)$acf[2]), 3)
)
# R^2 = 0.407, t = -12.79, residual ACF(1) > 0.95 — pure statistical mirage!

# 500-pair Monte Carlo proof: how often does p < 0.05 fire by pure illusion?
set.seed(901)
p_lvl <- replicate(500, {
  x <- cumsum(rnorm(240)); y <- cumsum(rnorm(240))
  summary(lm(y ~ x))$coefficients[2, 4]
})
p_dif <- replicate(500, {
  x <- cumsum(rnorm(240)); y <- cumsum(rnorm(240))
  summary(lm(diff(y) ~ diff(x)))$coefficients[2, 4]
})
cat(sprintf("False positive rate (p < 0.05): levels = %.1f%% | differenced = %.1f%%\n",
            100 * mean(p_lvl < 0.05), 100 * mean(p_dif < 0.05)))

# 5b. Real monthly regression with serial correlation -> HAC (Newey-West) SEs
m_growth <- lm(growth ~ stress, data = macro_ts)
resid_acf1 <- acf(resid(m_growth), plot = FALSE)$acf[2]
cat("Residual ACF(1) for growth ~ stress:", round(resid_acf1, 3), "\n")

hac_res <- coeftest(m_growth, vcov = NeweyWest(m_growth, lag = 12, prewhite = FALSE))

tibble(
  estimator = c("OLS (classical SE)", "OLS (Newey-West HAC, lag = 12)"),
  slope     = round(c(coef(m_growth)[2], hac_res[2, 1]), 3),
  se        = round(c(summary(m_growth)$coefficients[2, 2], hac_res[2, 2]), 4),
  t_stat    = round(c(summary(m_growth)$coefficients[2, 3], hac_res[2, 3]), 2),
  p_value   = signif(c(summary(m_growth)$coefficients[2, 4], hac_res[2, 4]), 3)
)
# Notice: slope (-0.438) does NOT change; SE grows 1.79x (0.0416 -> 0.0743)!
# 240 correlated months carry less independent information than 240 customers.


# ---- 6. AR, MA, ARMA & ARIMA: Memory & Forecasting (PRIMM #6) ---------------
# JARGON  : AR(p) = memory of past VALUES; MA(q) = memory of past SHOCKS.
# PLAIN   : AR shocks fade smoothly (ACF decays, PACF cuts off after lag p).
#           MA shocks stop abruptly (ACF cuts off after lag q, PACF decays).

set.seed(901)
sim_ar1 <- arima.sim(list(ar = 0.7), n = 300)
sim_ma1 <- arima.sim(list(ma = 0.6), n = 300)

tibble(
  lag      = 1:4,
  ar1_acf  = round(as.numeric(acf(sim_ar1, plot = FALSE)$acf[2:5]), 2),
  ar1_pacf = round(as.numeric(pacf(sim_ar1, plot = FALSE)$acf[1:4]), 2),
  ma1_acf  = round(as.numeric(acf(sim_ma1, plot = FALSE)$acf[2:5]), 2),
  ma1_pacf = round(as.numeric(pacf(sim_ma1, plot = FALSE)$acf[1:4]), 2)
)

# Classic Box-Jenkins Airline Model: ARIMA(0,1,1)(0,1,1)[12] on log(AirPassengers)
fit_airline <- Arima(lap, order = c(0, 1, 1), seasonal = c(0, 1, 1))
summary(fit_airline)

# White-noise check on residuals (Ljung-Box H0: no leftover autocorrelation)
lb_ap <- Box.test(residuals(fit_airline), lag = 24, type = "Ljung-Box", fitdf = 2)
cat(sprintf("Ljung-Box (lag 24): X2 = %.2f, df = %d, p = %.3f\n",
            lb_ap$statistic, lb_ap$parameter, lb_ap$p.value))
stopifnot("Airline residuals behave like white noise" = lb_ap$p.value > 0.05)

# 24-month forecast back-transformed with exp() to original passenger units
fc_log <- forecast(fit_airline, h = 24)
fc_df <- tibble(
  date = seq.Date(as.Date("1961-01-01"), by = "month", length.out = 24),
  mean = exp(as.numeric(fc_log$mean)),
  lo80 = exp(as.numeric(fc_log$lower[, 1])),
  hi80 = exp(as.numeric(fc_log$upper[, 1])),
  lo95 = exp(as.numeric(fc_log$lower[, 2])),
  hi95 = exp(as.numeric(fc_log$upper[, 2]))
)

ggplot() +
  geom_line(data = ts_to_tibble(ap, "passengers"),
            aes(date, passengers), colour = "grey30", linewidth = 0.7) +
  geom_ribbon(data = fc_df, aes(date, ymin = lo95, ymax = hi95),
              fill = "steelblue", alpha = 0.20) +
  geom_ribbon(data = fc_df, aes(date, ymin = lo80, ymax = hi80),
              fill = "steelblue", alpha = 0.35) +
  geom_line(data = fc_df, aes(date, mean),
            colour = "steelblue", linewidth = 0.9) +
  labs(
    title = "Airline model forecast: ARIMA(0,1,1)(0,1,1)[12] on log(AirPassengers)",
    subtitle = "Back-transformed with exp(); shaded bands show 80% and 95% intervals",
    x = NULL, y = "Passengers (thousands)"
  )


# ---- 7. Capstone Phase 1-3 Bridge: Persistence & Shock Innovations (PRIMM #7)
# Check BOTH stationarity tests on the macro stress index and activity growth.
bind_rows(
  stationarity_report(macro_ts$stress, "macro_ts$stress", "drift", "mu"),
  stationarity_report(macro_ts$growth, "macro_ts$growth", "drift", "mu")
)
# CLASSIC REAL-WORLD NUANCE: ADF rejects a unit root on `stress` (-3.27 < -2.88),
# while KPSS rejects stationarity (0.706 > 0.463)! That happens when a series
# is stationary yet VERY persistent (AR(1) phi ~ 0.91).

# [PREDICT] -------------------------------------------------------------------
# Look at the ACF and PACF of macro_ts$stress below.
# What AR(p) or MA(q) signature do you see?
# -----------------------------------------------------------------------------
tibble(
  lag  = 1:6,
  acf  = round(as.numeric(acf(macro_ts$stress, plot = FALSE)$acf[2:7]), 3),
  pacf = round(as.numeric(pacf(macro_ts$stress, plot = FALSE)$acf[1:6]), 3)
)
# Textbook AR(1): ACF decays smoothly (0.91, 0.81, 0.72...), PACF cuts off at lag 1!

# Compare auto.arima() vs explicit AR(1)
fit_auto <- auto.arima(macro_ts$stress)
fit_ar1  <- Arima(macro_ts$stress, order = c(1, 0, 0))
fit_auto
fit_ar1

# Capstone Phase 3 idea: extract standardized AR(1) INNOVATIONS (surprises)
# — NOT just raw stress levels — to spot when something unexpected happened!
innov_df <- macro_ts |>
  mutate(
    innov   = as.numeric(residuals(fit_ar1)),
    innov_z = as.numeric(scale(innov))
  )

cat("Surprise months |innov_z| > 2.0:", sum(abs(innov_df$innov_z) > 2.0), "\n")
cat("Surprise months |innov_z| > 2.5:", sum(abs(innov_df$innov_z) > 2.5), "\n")

innov_df |>
  arrange(desc(abs(innov_z))) |>
  select(month_date, stress, innov_z) |>
  head(8)

innov_plot_df <- innov_df |>
  select(month_date, stress, innov_z) |>
  pivot_longer(-month_date, names_to = "metric", values_to = "value") |>
  mutate(metric = factor(
    metric,
    levels = c("stress", "innov_z"),
    labels = c("1. Stress level (persistent AR(1), phi = 0.91)",
               "2. Standardised AR(1) innovations (surprise shocks)")
  ))

ggplot(innov_plot_df, aes(month_date, value)) +
  geom_line(colour = "steelblue", linewidth = 0.65) +
  geom_hline(
    data = tibble(
      metric = factor(
        "2. Standardised AR(1) innovations (surprise shocks)",
        levels = levels(innov_plot_df$metric)
      ),
      yint = c(-2, 2)
    ),
    aes(yintercept = yint),
    linetype = "dashed", colour = "#B2182B"
  ) +
  facet_wrap(~metric, ncol = 1, scales = "free_y") +
  labs(
    title = "Capstone Phase 3 bridge: stress levels vs unexpected AR(1) shocks",
    subtitle = "Persistent series stay high for months; innovations isolate the month of the surprise",
    x = NULL, y = NULL
  )

# [MAKE] ----------------------------------------------------------------------
# Next steps:
#   1. Audit `workshops/workshop-03/02_audit_buggy_ts.R` (6 silent AI bugs!).
#   2. Complete `workshops/workshop-03/exercises.qmd` (Parsons reordering,
#      co2 chronological holdout forecast, and Capstone cutoff robustness).
#   3. Build your own reproducible report from `workshops/workshop-03/report.qmd`.
# -----------------------------------------------------------------------------
