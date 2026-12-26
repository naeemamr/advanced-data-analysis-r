# =============================================================================
#  WORKSHOP 3 — AI-GENERATED TIME-SERIES CODE AUDIT (6 SILENT BUGS!)
#  Erroneous Example / Debugging-First Exercise
# =============================================================================
#
#  SCENARIO
#  --------
#  A junior analyst asked an AI assistant:
#    "Write an R script to evaluate a trend model on AirPassengers, check
#     seasonal demand changes, log-transform my stress index, test
#     stationarity, regress two series, and check DAX returns."
#
#  The script below runs from top to bottom with ZERO R errors — YET EVERY
#  SINGLE CONCLUSION IS MISLEADING OR FLAT-OUT BACKWARDS.
#
#  YOUR TASK (in pairs, before opening 02_audit_buggy_ts_solutions.R)
#  ------------------------------------------------------------------
#  1. Run this script and inspect its console output carefully.
#  2. Find ALL 6 SILENT BUGS hidden below.
#  3. For each bug, write down:
#       (a) what the script silently did wrong,
#       (b) how it distorts the conclusion,
#       (c) one exact fix + one `stopifnot()` test that would catch it.
# =============================================================================

library(tidyverse)
library(here)
library(urca)

clean_file <- here("data", "processed", "workshop-03", "macro_stress_clean.rds")
if (!file.exists(clean_file)) {
  source(here("workshops", "workshop-03", "01_prepare_ts.R"))
}
macro_ts <- readRDS(clean_file)
ap <- AirPassengers
lap <- log(ap)

# ---- Task 1: Evaluate a linear trend model with an 80/20 split --------------
# "A random 80/20 train/test split is standard machine-learning practice!"
set.seed(901)
ap_df <- tibble(t = seq_along(ap), passengers = as.numeric(ap))
train_idx <- sample(seq_len(nrow(ap_df)), size = floor(0.8 * nrow(ap_df)))
m_trend <- lm(passengers ~ t, data = ap_df[train_idx, ])
preds_test <- predict(m_trend, newdata = ap_df[-train_idx, ])
rmse_random <- sqrt(mean((ap_df$passengers[-train_idx] - preds_test)^2))

cat("\n--- Task 1: Random 80/20 split RMSE ---\n")
cat("Test RMSE:", round(rmse_random, 2), "(looks easy — future months leaked!)\n")

# ---- Task 2: Report Sep -> Oct 1960 demand change ---------------------------
# "Compare October directly to September."
sep_1960 <- as.numeric(window(ap, c(1960, 9), c(1960, 9)))
oct_1960 <- as.numeric(window(ap, c(1960, 10), c(1960, 10)))
raw_pct <- 100 * (oct_1960 / sep_1960 - 1)

cat("\n--- Task 2: Headline demand change Sep -> Oct 1960 ---\n")
cat("Airline demand fell by", round(raw_pct, 1), "%!\n")

# ---- Task 3: Log-transform the stress index before averaging ----------------
# "Take logs to reduce skew, and add na.rm = TRUE just in case."
mean_log_stress <- suppressWarnings(mean(log(macro_ts$stress), na.rm = TRUE))
cat("\n--- Task 3: Mean of log(stress) ---\n")
cat("mean(log(stress), na.rm = TRUE):", round(mean_log_stress, 3), "\n")

# ---- Task 4: Test whether log(AirPassengers) needs differencing -------------
# "Run ur.df() with default settings."
adf_default <- ur.df(as.numeric(lap), type = "trend")
cat("\n--- Task 4: Default ADF on log(AirPassengers) ---\n")
cat("ADF stat:", round(adf_default@teststat[1, 1], 2),
    "| 5% cv:", round(adf_default@cval[1, "5pct"], 2), "\n")
cat("Conclusion: log(AirPassengers) is stationary — no differencing needed!\n")

# ---- Task 5: Regress two series in levels & report classical SEs ------------
set.seed(303)
x_rw <- cumsum(rnorm(240))
y_rw <- cumsum(rnorm(240))
m_sp <- lm(y_rw ~ x_rw)

m_growth <- lm(growth ~ stress, data = macro_ts)
cat("\n--- Task 5: Levels regression + classical SEs ---\n")
cat("Random walks R^2:", round(summary(m_sp)$r.squared, 3),
    "| t =", round(summary(m_sp)$coefficients[2, 3], 2), "(highly significant!)\n")
cat("growth ~ stress classical SE:",
    round(summary(m_growth)$coefficients[2, 2], 4), "\n")

# ---- Task 6: Check DAX stationarity with KPSS & double-difference returns ---
dax <- as.numeric(EuStockMarkets[, "DAX"])
kpss_dax <- ur.kpss(dax, type = "tau")
dax_ret <- 100 * diff(log(dax))
dax_ret_diff <- diff(dax_ret)

cat("\n--- Task 6: KPSS on DAX level & extra difference on returns ---\n")
cat("KPSS stat:", round(kpss_dax@teststat, 3),
    "| 5% cv:", round(kpss_dax@cval[1, "5pct"], 3), "\n")
cat("Conclusion: stat > cv, so reject non-stationarity -> DAX level is stationary!\n")
cat("SD of DAX returns:", round(sd(dax_ret), 3),
    "| SD after extra diff():", round(sd(dax_ret_diff), 3), "\n")
