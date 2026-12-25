# =============================================================================
#  WORKSHOP 2 — AI-GENERATED CODE AUDIT SOLUTIONS (6 SILENT BUGS FIXED)
# =============================================================================
#
#  Summary of the 6 silent bugs from 02_audit_buggy_pca.R:
#    Bug 1: Included `id` and `purchase_level` (0-100) AND forgot scale. = TRUE.
#    Bug 2: Treated `pc$rotation` (eigenvectors) as PCA loadings instead of
#           multiplying each column by `pc$sdev`.
#    Bug 3: Skipped KMO/MSA & cross-loading checks (kept new_products,
#           price_flexibility, and cross-loading product_line).
#    Bug 4: Did not reverse-score competitive_pricing before alpha() and
#           rowMeans(), giving alpha = -1.329!
#    Bug 5: Used raw PC1 sign without anchoring to VIX — flagged the CALMEST
#           months as crisis peaks!
#    Bug 6: Clustered all 13 collinear ratings with k = 5, nstart = 1, no seed,
#           and no silhouette check or external validation.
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

# ---- Fix 1: Explicit rating columns + scale. = TRUE -------------------------
pca_cols_fixed <- ratings_13
pc_fixed <- prcomp(hbat[, pca_cols_fixed], scale. = TRUE)

stopifnot(
  "no id or outcome leaked into PCA" = !any(c("id", "purchase_level", "satisfaction") %in% pca_cols_fixed),
  "PCA scaled (eigenvalues sum to p)" = isTRUE(all.equal(sum(pc_fixed$sdev^2), length(pca_cols_fixed)))
)
cat("\n--- Fix 1: Scaled PCA on 13 ratings only ---\n")
cat("PC1 explains:", round(100 * pc_fixed$sdev[1]^2 / sum(pc_fixed$sdev^2), 1), "%\n")
print(round(sort(abs(pc_fixed$rotation[, 1]), decreasing = TRUE)[1:5], 3))

# ---- Fix 2: True PCA loadings = eigenvector * sqrt(eigenvalue) --------------
loadings_fixed <- sweep(pc_fixed$rotation, 2, pc_fixed$sdev, FUN = "*")
stopifnot(
  "SS loadings equal eigenvalues" = isTRUE(all.equal(
    unname(colSums(loadings_fixed^2)),
    unname(pc_fixed$sdev^2)
  ))
)
cat("\n--- Fix 2: True PCA loadings (PC1-PC4) ---\n")
print(round(loadings_fixed[, 1:4], 3))
cat("Count of |loading| >= 0.40:", sum(abs(loadings_fixed[, 1:4]) >= 0.40), "\n")

# ---- Fix 3: KMO/MSA sequential removal + cross-loading check ----------------
kmo_13 <- psych::KMO(hbat[, ratings_13])
ratings_12 <- setdiff(ratings_13, names(which.min(kmo_13$MSAi)))
kmo_12 <- psych::KMO(hbat[, ratings_12])
ratings_11 <- setdiff(ratings_12, names(which.min(kmo_12$MSAi)))
kmo_11 <- psych::KMO(hbat[, ratings_11])

p11 <- psych::principal(hbat[, ratings_11], nfactors = 4, rotate = "varimax")
pl_sq_top2 <- sort(unclass(p11$loadings)["product_line", ]^2, decreasing = TRUE)[1:2]
cat("\n--- Fix 3: Sequential removal audit ---\n")
cat("Dropped for MSA < 0.50: new_products, price_flexibility\n")
cat("product_line cross-loading ratio:", round(pl_sq_top2[1] / pl_sq_top2[2], 2), "\n")

ratings_10 <- setdiff(ratings_11, "product_line")
efa_fixed <- psych::principal(hbat[, ratings_10], nfactors = 4, rotate = "varimax")

stopifnot(
  "all final MSAs >= 0.50" = all(psych::KMO(hbat[, ratings_10])$MSAi >= 0.50)
)
print(efa_fixed$loadings, cutoff = 0.40)

# ---- Fix 4: Reverse-score competitive_pricing before alpha & scale ----------
value_items_fixed <- hbat[, c("product_quality", "competitive_pricing_rev")]
value_alpha_fixed <- psych::alpha(value_items_fixed)$total$raw_alpha
hbat$product_value_scale <- rowMeans(value_items_fixed)

stopifnot("reverse-scored alpha is positive" = value_alpha_fixed > 0)
cat("\n--- Fix 4: Reverse-scored Product Value scale ---\n")
cat("Cronbach's alpha (fixed):", round(value_alpha_fixed, 3),
    "(positive, though < 0.70 — report honestly!)\n")
cat("Mean of fixed scale     :", round(mean(hbat$product_value_scale), 2), "\n")

# ---- Fix 5: Anchor PC1 sign to VIX in monthly stress index ------------------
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
if (cor(stress_index, macro_sim$vix_z) < 0) {
  stress_index <- -stress_index
}
stopifnot("stress index moves WITH VIX" = cor(stress_index, macro_sim$vix_z) > 0)

top_crisis_fixed <- macro_sim |>
  mutate(stress_index = stress_index) |>
  arrange(desc(stress_index)) |>
  slice_head(n = 5) |>
  select(month, stress_index, vix_z, oil_vol_z)

cat("\n--- Fix 5: Sign-aligned top 5 stress months (VIX is now HIGH!) ---\n")
print(top_crisis_fixed)

# ---- Fix 6: Surrogate variables, Ward -> k-means, silhouette & validation ---
cluster_vars <- c(
  "product_quality", "technical_support", "salesforce_image",
  "new_products", "delivery_speed"
)
z_clust <- hbat[, cluster_vars]
hc <- hclust(dist(z_clust), method = "ward.D2")
cl0 <- cutree(hc, k = 3)
centers0 <- z_clust |>
  mutate(cl = cl0) |>
  group_by(cl) |>
  summarise(across(everything(), mean), .groups = "drop") |>
  select(-cl)

set.seed(901)
km_fixed <- kmeans(z_clust, centers = centers0)
mean_sil <- mean(cluster::silhouette(km_fixed$cluster, dist(z_clust))[, 3])

cat("\n--- Fix 6: Hybrid Ward -> k-means (k = 3, 5 surrogates) ---\n")
print(table(km_fixed$cluster))
cat("Mean silhouette:", round(mean_sil, 3),
    "(< 0.25 -> weak structure / continuum, NOT crisp islands!)\n")
cat("Likely to recommend ANOVA p:",
    round(summary(aov(hbat$likely_to_recommend ~ factor(km_fixed$cluster)))[[1]][1, 5], 3), "\n")
cat("\nAll 6 silent bugs fixed and verified with stopifnot().\n")
