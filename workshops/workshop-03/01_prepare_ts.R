# =============================================================================
# Workshop 3 - Pipeline step 1: prepare the monthly macro-stress time series
#
# What this script does, in one sentence:
#   It reads the untouched raw CSV, parses calendar months into real Dates,
#   enforces strict chronological order and monthly spacing, adds lags and
#   first differences, checks every assumption with stopifnot(), and saves.
#
# Input : data/raw/macro_stress_ts.csv                         (never modified)
# Output: data/processed/workshop-03/macro_stress_clean.csv    (rebuilt every run)
#         data/processed/workshop-03/macro_stress_clean.rds    (keeps Date type)
#
# Run it: open the project (.Rproj), then in the Console type
#   source("workshops/workshop-03/01_prepare_ts.R")
# =============================================================================

# ---- 1. Packages ------------------------------------------------------------
library(tidyverse)
library(here)

# ---- 2. Import --------------------------------------------------------------
raw <- read_csv(
  here("data", "raw", "macro_stress_ts.csv"),
  show_col_types = FALSE
)

# ---- 3. Transform -----------------------------------------------------------
clean <- raw |>
  mutate(month_date = ym(month)) |>
  arrange(month_date) |>
  mutate(
    # Use dplyr::lag() explicitly because stats::lag() also exists.
    stress_lag1 = dplyr::lag(stress),
    d_stress    = stress - dplyr::lag(stress),
    d_growth    = growth - dplyr::lag(growth)
  ) |>
  relocate(month, month_date, stress, growth, stress_lag1, d_stress, d_growth)

# ---- 4. Check ---------------------------------------------------------------
# In time-series analysis, broken dates or silent gaps destroy every lag!
day_gaps <- as.integer(diff(clean$month_date))

stopifnot(
  "expected 240 monthly observations" = nrow(clean) == 240,
  "expected 7 columns after prep"       = ncol(clean) == 7,
  "no duplicate months"                 = !any(duplicated(clean$month_date)),
  "strictly consecutive monthly dates"  = all(day_gaps %in% 28:31),
  "no missing raw stress/growth values" = sum(is.na(clean[, c("month_date", "stress", "growth")])) == 0,
  "exactly 1 leading NA in stress_lag1" = sum(is.na(clean$stress_lag1)) == 1,
  "exactly 1 leading NA in d_stress"    = sum(is.na(clean$d_stress)) == 1,
  "exactly 1 leading NA in d_growth"    = sum(is.na(clean$d_growth)) == 1
)

# ---- 5. Save ----------------------------------------------------------------
out_dir <- here("data", "processed", "workshop-03")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

write_csv(clean, file.path(out_dir, "macro_stress_clean.csv"))
saveRDS(clean,   file.path(out_dir, "macro_stress_clean.rds"))

message("Clean time-series data saved: ", nrow(clean), " rows x ", ncol(clean), " columns.")
