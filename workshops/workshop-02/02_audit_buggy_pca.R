# =============================================================================
#  WORKSHOP 2 — AI-GENERATED CODE AUDIT (6 SILENT BUGS!)
#  Erroneous Example / Debugging-First Exercise
# =============================================================================
#
#  SCENARIO
#  --------
#  A junior analyst pasted HBAT and the simulated monthly macro indicators
#  into an AI chatbot and asked:
#    "Write me a complete R script that runs PCA, 4-factor analysis,
#     Cronbach's alpha, customer segmentation, and a monthly stress index."
#
#  The script below runs from top to bottom with ZERO R errors or warnings
#  that stop execution — YET EVERY SINGLE CONCLUSION IS WRONG.
#
#  YOUR TASK (in pairs, before opening 02_audit_buggy_pca_solutions.R)
#  ------------------------------------------------------------------
#  1. Run this script and inspect its outputs carefully.
#  2. Find ALL 6 SILENT BUGS hidden below.
#  3. For each bug, write down:
#       (a) what the script silently did wrong,
#       (b) how it distorts the business/economic conclusion,
#       (c) one exact fix + one `stopifnot()` test that would catch it.
# =============================================================================

library(tidyverse)
library(here)
library(psych)
library(cluster)

clean_file <- here("data", "processed", "workshop-02", "hbat_clean.rds")
if (!file.exists(clean_file)) {
  source(here("workshops", "workshop-02", "01_prepare_hbat.R"))
}
hbat <- readRDS(clean_file)

ratings_13 <- c(
  "product_quality", "e_commerce", "technical_support",
  "complaint_resolution", "advertising", "product_line",
  "salesforce_image", "competitive_pricing", "warranty_claims",
  "new_products", "order_billing", "price_flexibility", "delivery_speed"
)

# ---- Task 1: Run PCA on the HBAT data ---------------------------------------
# "Using all numeric customer columns gives PCA the most information!"
pca_cols <- c("id", ratings_13, "purchase_level")
pc_model <- prcomp(hbat[, pca_cols])

cat("\n--- Task 1: PC1 variance share and top weights ---\n")
cat("PC1 explains:", round(100 * pc_model$sdev[1]^2 / sum(pc_model$sdev^2), 1), "%\n")
print(round(sort(abs(pc_model$rotation[, 1]), decreasing = TRUE)[1:5], 3))

# ---- Task 2: Identify which variables load >= 0.40 on PC1-PC4 ---------------
# "The rotation matrix contains the PCA loadings."
pca_loadings <- pc_model$rotation[, 1:4]
cat("\n--- Task 2: Variables with |loading| >= 0.40 on PC1-PC4 ---\n")
print(round(pca_loadings, 3))
cat("Count of |entry| >= 0.40:", sum(abs(pca_loadings) >= 0.40), "\n")

# ---- Task 3: Extract 4 rotated factors from all ratings ---------------------
# "Skipping suitability checks saves time because we already know k = 4."
efa_model <- psych::principal(hbat[, ratings_13], nfactors = 4, rotate = "varimax")
cat("\n--- Task 3: 4-factor Varimax solution (all 13 ratings) ---\n")
print(efa_model$loadings, cutoff = 0.40)

# ---- Task 4: Compute Product Value scale reliability ------------------------
# "Average the two items that load on Product Value and check alpha."
value_items <- hbat[, c("product_quality", "competitive_pricing")]
value_alpha <- suppressWarnings(suppressMessages(
  psych::alpha(value_items)$total$raw_alpha
))
hbat$product_value_scale <- rowMeans(value_items)
cat("\n--- Task 4: Product Value scale ---\n")
cat("Product Value Cronbach's alpha:", round(value_alpha, 3), "\n")
cat("Mean of Product Value scale   :", round(mean(hbat$product_value_scale), 2), "\n")

# ---- Task 5: Build a monthly economic stress index (Capstone bridge) --------
set.seed(901)
n_months <- 120
latent_stress <- as.numeric(
  arima.sim(model = list(ar = 0.85), n = n_months, sd = sqrt(1 - 0.85^2))
)
macro_sim <- tibble(
  month     = seq.Date(as.Date("2015-01-01"), by = "month", length.out = n_months),
  vix_z     = 0.90 * latent_stress + rnorm(n_months, 0, sqrt(1 - 0.90^2)),
  oil_vol_z = 0.80 * latent_stress + rnorm(n_months, 0, sqrt(1 - 0.80^2)),
  gscpi_z   = 0.70 * latent_stress + rnorm(n_months, 0, sqrt(1 - 0.70^2)),
  usd_z     = 0.60 * latent_stress + rnorm(n_months, 0, sqrt(1 - 0.60^2)),
  food_z    = 0.30 * latent_stress + rnorm(n_months, 0, sqrt(1 - 0.30^2))
)

pc_stress <- prcomp(macro_sim[, -1], scale. = TRUE)
stress_index <- pc_stress$x[, 1]
top_crisis_months <- macro_sim |>
  mutate(stress_index = stress_index) |>
  arrange(desc(stress_index)) |>
  slice_head(n = 5) |>
  select(month, stress_index, vix_z, oil_vol_z)

cat("\n--- Task 5: 'Top 5 highest-stress crisis months' ---\n")
print(top_crisis_months)

# ---- Task 6: Segment customers into 5 distinct clusters ---------------------
# "Use all 13 ratings and k = 5 so managers get rich segments."
km_5 <- kmeans(hbat[, ratings_13], centers = 5, nstart = 1)
cat("\n--- Task 6: Customer segment sizes (no diagnostics checked) ---\n")
print(table(km_5$cluster))
cat("Conclusion: HBAT has 5 distinct natural customer segments!\n")
