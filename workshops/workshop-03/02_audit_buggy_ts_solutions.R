# =============================================================================
#  WORKSHOP 3 — AI-GENERATED TIME-SERIES CODE AUDIT SOLUTIONS (6 BUGS FIXED)
# =============================================================================
#
#  Summary of the 6 silent bugs from 02_audit_buggy_ts.R:
#    Bug 1: Random 80/20 split leaks future months into training; use a
#           chronological holdout (train early, test late).
#    Bug 2: Raw Sep -> Oct comparison ignores seasonality (-9.3% vs +4.4% SA!).
#    Bug 3: log(stress) with na.rm = TRUE silently drops all stress <= 0 rows.
#    Bug 4: ur.df() with default lags = 1 misses monthly seasonality and
#           falsely calls log(AirPassengers) stationary.
#    Bug 5: Regressed unrelated random walks in levels (spurious R^2 = 0.407)
#           and used classical SEs on serially correlated residuals (ACF1 = 0.653).
#    Bug 6: Read KPSS null hypothesis backwards (H0 = stationary!) and
#           over-differenced already-stationary DAX returns (inflates SD).
# =============================================================================

library(tidyverse)
library(here)
library(urca)
library(sandwich)
library(lmtest)

clean_file <- here("data", "processed", "workshop-03", "macro_stress_clean.rds")
if (!file.exists(clean_file)) {
  source(here("workshops", "workshop-03", "01_prepare_ts.R"))
}
macro_ts <- readRDS(clean_file)
ap <- AirPassengers
lap <- log(ap)

# ---- Fix 1: Chronological holdout split (last 24 months held out) -----------
ap_df <- tibble(t = seq_along(ap), passengers = as.numeric(ap))
split_point <- nrow(ap_df) - 24
train_df <- ap_df[1:split_point, ]
test_df  <- ap_df[(split_point + 1):nrow(ap_df), ]

stopifnot("test set strictly after train set" = min(test_df$t) > max(train_df$t))
m_trend <- lm(passengers ~ t, data = train_df)
preds_test <- predict(m_trend, newdata = test_df)
rmse_chrono <- sqrt(mean((test_df$passengers - preds_test)^2))

cat("\n--- Fix 1: Chronological holdout (last 24 months) ---\n")
cat("Chronological linear-trend RMSE:", round(rmse_chrono, 2), "(honest out-of-sample error)\n")

# ---- Fix 2: Seasonally adjust before comparing neighbouring months ----------
d_ap <- decompose(lap, type = "additive")
sa_ap <- exp(lap - d_ap$seasonal)
sep_sa <- as.numeric(window(sa_ap, c(1960, 9), c(1960, 9)))
oct_sa <- as.numeric(window(sa_ap, c(1960, 10), c(1960, 10)))
sa_pct <- 100 * (oct_sa / sep_sa - 1)

stopifnot("seasonally adjusted growth is positive" = sa_pct > 0)
cat("\n--- Fix 2: Seasonally adjusted Sep -> Oct 1960 ---\n")
cat("Underlying demand actually GREW by", round(sa_pct, 1), "%!\n")

# ---- Fix 3: Guard against logging non-positive series -----------------------
can_log <- all(macro_ts$stress > 0)
cat("\n--- Fix 3: Check positivity before log() ---\n")
cat("Can log(stress)?", can_log, "| rows <= 0:", sum(macro_ts$stress <= 0), "\n")
cat("Use levels or first differences; mean(stress) =", round(mean(macro_ts$stress), 3), "\n")

# ---- Fix 4: Set lags = 12 (AIC) for monthly data in ur.df() -----------------
adf_12 <- ur.df(as.numeric(lap), type = "trend", lags = 12, selectlags = "AIC")
stopifnot(
  "proper-lag ADF flags log(AP) as non-stationary" =
    adf_12@teststat[1, 1] > adf_12@cval[1, "5pct"]
)
cat("\n--- Fix 4: Proper-lag ADF (lags = 12, AIC) on log(AirPassengers) ---\n")
cat("ADF stat:", round(adf_12@teststat[1, 1], 2),
    "| 5% cv:", round(adf_12@cval[1, "5pct"], 2),
    "-> fail to reject unit root (differencing IS needed!)\n")

# ---- Fix 5: Difference random walks & report Newey-West HAC SEs -------------
set.seed(303)
x_rw <- cumsum(rnorm(240))
y_rw <- cumsum(rnorm(240))
m_sp_diff <- lm(diff(y_rw) ~ diff(x_rw))

stopifnot(
  "differenced random walks show no spurious significance" =
    summary(m_sp_diff)$coefficients[2, 4] > 0.05
)

m_growth <- lm(growth ~ stress, data = macro_ts)
hac_growth <- coeftest(m_growth, vcov = NeweyWest(m_growth, lag = 12, prewhite = FALSE))
stopifnot(
  "HAC SE exceeds classical SE under positive serial correlation" =
    hac_growth[2, 2] > summary(m_growth)$coefficients[2, 2]
)

cat("\n--- Fix 5: Differenced random walks & HAC SEs ---\n")
cat("Differenced R^2:", round(summary(m_sp_diff)$r.squared, 3),
    "| p =", round(summary(m_sp_diff)$coefficients[2, 4], 3), "\n")
cat("growth ~ stress classical SE:", round(summary(m_growth)$coefficients[2, 2], 4),
    "| HAC SE (lag 12):", round(hac_growth[2, 2], 4), "\n")

# ---- Fix 6: Read KPSS correctly (H0 = stationary) & don't over-difference ---
dax <- as.numeric(EuStockMarkets[, "DAX"])
kpss_dax <- ur.kpss(dax, type = "tau")
dax_ret <- 100 * diff(log(dax))
kpss_ret <- ur.kpss(dax_ret, type = "mu")

stopifnot(
  "KPSS rejects stationarity on DAX level" = kpss_dax@teststat > kpss_dax@cval[1, "5pct"],
  "KPSS does NOT reject stationarity on DAX returns" = kpss_ret@teststat <= kpss_ret@cval[1, "5pct"]
)

cat("\n--- Fix 6: Correct KPSS interpretation & no over-differencing ---\n")
cat("DAX level KPSS:", round(kpss_dax@teststat, 3), "> 0.146 -> NON-stationary!\n")
cat("DAX returns KPSS:", round(kpss_ret@teststat, 3), "<= 0.463 -> STATIONARY (stop differencing!)\n")
cat("SD of DAX returns:", round(sd(dax_ret), 3),
    "(extra diff inflates SD to", round(sd(diff(dax_ret)), 3), ")\n")
cat("\nAll 6 silent time-series bugs fixed and verified with stopifnot().\n")
