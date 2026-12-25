# =============================================================================
#  WORKSHOP 2 — PCA, FACTOR ANALYSIS & CLUSTERING IN R
#  BINF 901 Advanced Data Analysis · GIU · Winter 2026
#
#  Dataset : HBAT B2B customer survey (100 customers × 13 perception ratings)
#            + simulated 120-month macro-stress panel (Capstone Phase 2 bridge)
#  Input   : data/processed/workshop-02/hbat_clean.rds
#  Output  : console diagnostics, ggplot2 visuals (optional saves to outputs/)
# =============================================================================
#
#  HOW THIS SCRIPT TEACHES CODE (READ BEFORE RUNNING)
#  --------------------------------------------------
#  In the AI era, anyone can generate 40 lines of PCA code in two seconds.
#  The hard — and valuable — skill is PREDICTING what code should do,
#  NOTICING when output violates assumptions, SABOTAGING a parameter to see
#  why it matters, and AUDITING silent bugs that throw zero R errors.
#
#  Every section follows the PRIMM / Use-Modify-Create loop:
#    [PREDICT]           Pause BEFORE running. Write down your guess.
#    [RUN & INVESTIGATE] Run line by line (Ctrl+Enter / Cmd+Return) and check.
#    [MODIFY / SABOTAGE] Break one assumption on purpose to watch what shifts.
#    [AI AUDIT]          What an AI-generated script quietly gets wrong.
#    [MAKE]              Transfer the pattern to a new dataset on your own.
#
#  Open the clickable outline in RStudio: Ctrl+Shift+O (Mac: Cmd+Shift+O).
# =============================================================================


# ---- 0. Packages & Clean Data -----------------------------------------------
# NOTE ON NAMESPACE CONFLICTS:
#   Loading `psych` after `tidyverse` masks `ggplot2::alpha()` with
#   `psych::alpha()` (Cronbach's alpha). Always qualify psych::alpha(...)
#   so readers know immediately which function you mean.

library(tidyverse)
library(here)
library(psych)       # KMO, Bartlett, principal(), fa(), alpha()
library(cluster)     # silhouette()
library(car)         # vif()
library(broom)       # tidy() regression tables

theme_set(theme_minimal(base_size = 12))

clean_file <- here("data", "processed", "workshop-02", "hbat_clean.rds")
if (!file.exists(clean_file)) {
  source(here("workshops", "workshop-02", "01_prepare_hbat.R"))
}
hbat <- readRDS(clean_file)

# Define the 13 perception ratings (0-10 scale) once and reuse everywhere.
ratings_13 <- c(
  "product_quality", "e_commerce", "technical_support",
  "complaint_resolution", "advertising", "product_line",
  "salesforce_image", "competitive_pricing", "warranty_claims",
  "new_products", "order_billing", "price_flexibility", "delivery_speed"
)

# Order matching the four latent blocks + standalone items (purely visual).
ratings_grouped <- c(
  "complaint_resolution", "delivery_speed", "order_billing",
  "salesforce_image", "e_commerce", "advertising",
  "technical_support", "warranty_claims",
  "product_quality", "competitive_pricing",
  "product_line", "price_flexibility", "new_products"
)

# Helper: extract loadings (correlation of each variable with each PC)
# from a prcomp() object. Do NOT confuse with pc$rotation (eigenvectors)!
get_pca_loadings <- function(pc_obj) {
  sweep(pc_obj$rotation, 2, pc_obj$sdev, FUN = "*")
}

glimpse(hbat)


# ---- 1. Why Do We Need PCA? The Multicollinearity Trap (PRIMM #1) -----------
# JARGON  : "multicollinearity" & "VIF (Variance Inflation Factor)"
# PLAIN   : two or more predictors carry overlapping information. The
#           regression cannot tell which predictor deserves the credit, so
#           coefficients wobble and their standard errors inflate.
#           VIF = 1 / (1 - R^2_j). VIF = 1 means zero overlap; > 5 warning;
#           > 10 serious problem.
# EXAMPLE : e_commerce and salesforce_image move closely together (r = 0.79).

# 1a. Correlation heatmap of all 13 ratings in grouped order
cor_mat_13 <- cor(hbat[, ratings_grouped])

cor_long_13 <- cor_mat_13 |>
  as.data.frame() |>
  rownames_to_column("var_1") |>
  pivot_longer(-var_1, names_to = "var_2", values_to = "r") |>
  mutate(
    var_1 = factor(var_1, levels = ratings_grouped),
    var_2 = factor(var_2, levels = rev(ratings_grouped))
  )

ggplot(cor_long_13, aes(var_1, var_2, fill = r)) +
  geom_tile(colour = "white") +
  geom_text(aes(label = sprintf("%.2f", r)), size = 2.5) +
  scale_fill_gradient2(
    low = "#2166AC", mid = "white", high = "#B2182B",
    midpoint = 0, limits = c(-1, 1)
  ) +
  labs(
    title = "HBAT perception ratings: 78 pairwise correlations",
    subtitle = "Four red blocks show overlapping groups; new_products stands alone",
    x = NULL, y = NULL, fill = "r"
  ) +
  theme(axis.text.x = element_text(angle = 40, hjust = 1))

# Check the strongest pairs directly.
round(cor_mat_13["complaint_resolution", "delivery_speed"], 3)
round(cor_mat_13["e_commerce", "salesforce_image"], 3)

# [PREDICT] -------------------------------------------------------------------
# Look at the bivariate correlation of e_commerce with satisfaction below.
# Suppose we regress satisfaction on 10 ratings simultaneously.
# Before running `m_10`:
#   1. Do you expect e_commerce's regression coefficient to be POSITIVE or
#      NEGATIVE?
#   2. Will its VIF exceed the classic "VIF > 5" alarm rule?
# -----------------------------------------------------------------------------
round(cor(hbat$e_commerce, hbat$satisfaction), 3)

# [RUN & INVESTIGATE] ---------------------------------------------------------
ratings_10 <- setdiff(
  ratings_13,
  c("new_products", "price_flexibility", "product_line")
)

ols_formula_10 <- reformulate(ratings_10, response = "satisfaction")
m_10 <- lm(ols_formula_10, data = hbat)

# Compare simple correlation (r_sat) vs partial OLS coefficient + VIF
m_10_audit <- tidy(m_10) |>
  filter(term != "(Intercept)") |>
  mutate(
    r_sat = map_dbl(term, \(col) cor(hbat[[col]], hbat$satisfaction)),
    vif   = as.numeric(car::vif(m_10))
  ) |>
  select(term, r_sat, estimate, std.error, statistic, p.value, vif)

print(m_10_audit, n = 10)
cat("R-squared:", round(summary(m_10)$r.squared, 3), "\n")

# SURPRISE!
#   e_commerce correlates +0.283 with satisfaction, yet its OLS coefficient
#   flips to -0.417 (t = -3.09, p < 0.01) even though its VIF is ONLY 2.73!
#   Why? It shares r = 0.79 with salesforce_image (coef = +0.781). The model
#   cannot cleanly separate them — a classic sign-flip caused by overlap.
#
# [AI AUDIT] ------------------------------------------------------------------
# If an analyst asks an LLM "which rating hurts satisfaction?" from `m_10`,
# it may cheerfully advise "cut e-commerce spending!". Never interpret partial
# regression signs without inspecting bivariate correlations and VIFs first.
# -----------------------------------------------------------------------------


# ---- 2. PCA Intuition in Two Dimensions (PRIMM #2) --------------------------
# JARGON  : Four words students constantly mix up in PCA:
#   - EIGENVALUE  : variance carried by one principal component (spread along
#                   the new axis). For standardised data, eigenvalues sum to p
#                   (the number of input variables).
#   - EIGENVECTOR : the axis direction / weights (pc$rotation). Tells you how
#                   much of each standardised variable forms the new score.
#   - LOADING     : correlation between an original variable and a component:
#                   loading = eigenvector * sqrt(eigenvalue). THIS is what we
#                   read to name/interpret a component!
#   - SCORE       : each observation's coordinate on the new axis (pc$x).
#
# EXAMPLE : complaint_resolution & delivery_speed (r = 0.87). Standardised
#           total variance = 2.0.

pair_2d <- hbat |>
  select(complaint_resolution, delivery_speed)

r_pair <- cor(pair_2d$complaint_resolution, pair_2d$delivery_speed)

# [PREDICT] -------------------------------------------------------------------
# When two variables are standardised and correlated at r = 0.87:
#   1. What is the sum of the two eigenvalues?
#   2. Roughly how much variance will PC1 capture? (Hint: 1 + r vs 1 - r.)
#   3. Will the two eigenvector weights be equal or different?
# -----------------------------------------------------------------------------

# [RUN & INVESTIGATE] ---------------------------------------------------------
pc_2d <- prcomp(pair_2d, scale. = TRUE)

eig_2d <- pc_2d$sdev^2
tibble(
  component   = c("PC1", "PC2"),
  eigenvalue  = round(eig_2d, 3),
  pct_var     = round(100 * eig_2d / sum(eig_2d), 1),
  exact_check = round(c(1 + r_pair, 1 - r_pair), 3)
)

# Weights (eigenvectors): unit-length direction vector
round(pc_2d$rotation, 3)

# Loadings: correlation of each variable with PC1 and PC2
load_2d <- get_pca_loadings(pc_2d)
round(load_2d, 3)

# Sanity check: sum of squared loadings in a column equals the eigenvalue!
stopifnot(
  "2D eigenvalues sum to 2" = isTRUE(all.equal(sum(eig_2d), 2)),
  "SS loadings = eigenvalue" = isTRUE(all.equal(
    unname(colSums(load_2d^2)), unname(eig_2d)
  ))
)

# Flip sign if negative so higher PC1 score = better post-sale service
pc1_2d_score <- if (cor(pc_2d$x[, 1], pair_2d$complaint_resolution) < 0) {
  -pc_2d$x[, 1]
} else {
  pc_2d$x[, 1]
}

# Inspect scores for customers 2, 3, and 4 alongside their raw ratings.
pair_2d_scores <- hbat |>
  select(id, complaint_resolution, delivery_speed) |>
  mutate(pc1_score = round(pc1_2d_score, 2)) |>
  filter(id %in% c(2, 3, 4))
pair_2d_scores

# Visualise the standardised cloud and its PC1 axis (45-degree diagonal).
pair_2d_z <- pair_2d |>
  mutate(
    z_complaint = as.numeric(scale(complaint_resolution)),
    z_delivery  = as.numeric(scale(delivery_speed))
  )

slope_pc1 <- pc_2d$rotation["delivery_speed", 1] /
  pc_2d$rotation["complaint_resolution", 1]

ggplot(pair_2d_z, aes(z_complaint, z_delivery)) +
  geom_point(alpha = 0.75, colour = "grey30", size = 2) +
  geom_abline(
    intercept = 0, slope = slope_pc1,
    colour = "#B2182B", linewidth = 1.1
  ) +
  coord_equal() +
  labs(
    title = "PCA in 2D: PC1 captures 93.3% of the total variance",
    subtitle = paste0(
      "r = ", round(r_pair, 2),
      " -> eigenvalue 1 = ", round(eig_2d[1], 2),
      " of 2.0 (red line = PC1 axis)"
    ),
    x = "Complaint Resolution (z-score)",
    y = "Delivery Speed (z-score)"
  )


# ---- 3. Full PCA on 13 Ratings & The Scaling Sabotage (PRIMM #3) ------------
# Use -> Modify: first run a correct scaled PCA, then sabotage scale. = FALSE.

# [PREDICT] -------------------------------------------------------------------
# With all 13 HBAT ratings standardised (total variance = 13):
#   1. How many components do you guess have eigenvalue > 1 (Kaiser rule)?
#   2. Will Kaiser (> 1), the scree elbow, and ">= 60% variance" all agree?
# -----------------------------------------------------------------------------

# [RUN & INVESTIGATE] ---------------------------------------------------------
pc_13 <- prcomp(hbat[, ratings_13], scale. = TRUE)

eig_tbl_13 <- tibble(
  pc          = seq_along(pc_13$sdev),
  eigenvalue  = pc_13$sdev^2,
  pct_var     = 100 * eigenvalue / sum(eigenvalue),
  cum_pct_var = cumsum(pct_var)
)
print(eig_tbl_13, n = 13)

# Compare stopping rules:
cat("Kaiser (eigenvalue > 1) keeps:", sum(eig_tbl_13$eigenvalue > 1), "PCs\n")
cat("First PC reaching >= 60% var :", which(eig_tbl_13$cum_pct_var >= 60)[1], "PCs\n")

# Scree plot with Kaiser threshold (eigenvalue = 1)
ggplot(eig_tbl_13, aes(pc, eigenvalue)) +
  geom_line(colour = "steelblue", linewidth = 0.9) +
  geom_point(size = 2.8, colour = "steelblue") +
  geom_hline(yintercept = 1, linetype = "dashed", colour = "#B2182B") +
  scale_x_continuous(breaks = 1:13) +
  labs(
    title = "Scree plot: PCA on 13 standardised HBAT ratings",
    subtitle = "PC5 has eigenvalue 1.005 — Kaiser barely keeps it by 0.005",
    x = "Principal component",
    y = "Eigenvalue (variance explained)"
  )

# Inspect unrotated loadings on PC1-PC5: WHY is PC5 suspicious?
load_13 <- round(get_pca_loadings(pc_13)[, 1:5], 3)
load_13
# LOOK AT PC5: new_products loads ~0.97 and almost nothing else loads!
# A component carrying a single variable is NOT a shared latent dimension.
# LOOK AT e_commerce: middling loadings across multiple PCs -> hard to name!

# [MODIFY / SABOTAGE A] -------------------------------------------------------
# What if we omit `scale. = TRUE`? Remember: R's prcomp() DEFAULTS to
# scale. = FALSE! Even when all columns are "0-10 ratings", their SDs differ.
# -----------------------------------------------------------------------------
rating_sds <- hbat |>
  select(all_of(ratings_13)) |>
  summarise(across(everything(), sd)) |>
  pivot_longer(everything(), names_to = "rating", values_to = "sd") |>
  arrange(desc(sd))

print(rating_sds, n = 13)

pc_13_unscaled <- prcomp(hbat[, ratings_13], scale. = FALSE)
tibble(
  rating        = ratings_13,
  sd_raw        = sapply(hbat[, ratings_13], sd),
  pc1_scaled_w  = round(abs(pc_13$rotation[, 1]), 3),
  pc1_unscaled_w = round(abs(pc_13_unscaled$rotation[, 1]), 3)
) |>
  arrange(desc(pc1_unscaled_w)) |>
  print(n = 13)
# Notice how competitive_pricing (SD = 1.55) jumps to #1 weight in unscaled PCA,
# while e_commerce (SD = 0.70) and delivery_speed (SD = 0.73) get squashed!

# [MODIFY / SABOTAGE B] -------------------------------------------------------
# Even worse: accidentally leave purchase_level (0-100%, SD ~ 9) in unscaled PCA.
# -----------------------------------------------------------------------------
pc_leak <- prcomp(
  hbat |> select(all_of(ratings_13), purchase_level),
  scale. = FALSE
)
cat("Variance share of PC1 with leaked purchase_level:",
    round(100 * pc_leak$sdev[1]^2 / sum(pc_leak$sdev^2), 1), "%\n")
round(sort(abs(pc_leak$rotation[, 1]), decreasing = TRUE)[1:4], 3)
# purchase_level completely hijacks PC1 purely because its units are 0-100!

# [AI AUDIT] ------------------------------------------------------------------
# ALWAYS write `scale. = TRUE` explicitly in prcomp(), and pass an explicit
# character vector of intended columns (never `everything()` or `where(is.numeric)`).
# -----------------------------------------------------------------------------


# ---- 4. Suitability, Factor Analysis & Rotation (PRIMM #4) ------------------
# JARGON  : PCA vs Common Factor Analysis (EFA)
# PLAIN   : PCA rearranges ALL variance (shared + noise) to compress columns.
#           Common factor analysis models ONLY the SHARED variance, separating:
#             1 = communality (h^2, shared) + uniqueness (u^2, specific/noise).
# EXAMPLE : In survey data, we want nameable dimensions -> rotate components
#           (psych::principal) and cross-check with common factors (psych::fa).

# 4a. Are the 13 ratings suitable for factor extraction?
#   - Bartlett's test of sphericity: H0 = correlation matrix is identity (no overlap)
#   - KMO (Kaiser-Meyer-Olkin) & per-variable MSA: >= 0.80 great, >= 0.70 good,
#     >= 0.60 mediocre, >= 0.50 miserable, < 0.50 UNACCEPTABLE.
bart_13 <- psych::cortest.bartlett(cor(hbat[, ratings_13]), n = nrow(hbat))
cat(sprintf("Bartlett (13 ratings): chi2 = %.1f, df = %d, p = %.2e\n",
            bart_13$chisq, bart_13$df, bart_13$p.value))

kmo_13 <- psych::KMO(hbat[, ratings_13])
cat("Overall KMO (13 ratings):", round(kmo_13$MSA, 3), "\n")
round(sort(kmo_13$MSAi), 3)

# [PREDICT] -------------------------------------------------------------------
# Both new_products (0.314) and price_flexibility (0.444) are below 0.50.
# Why should we drop ONLY the lowest one, recompute KMO, and THEN check again,
# instead of dropping both at once?
# -----------------------------------------------------------------------------

# [RUN & INVESTIGATE] ---------------------------------------------------------
# Sequential removal: dropping one changes ALL partial correlations in KMO!
ratings_12 <- setdiff(ratings_13, "new_products")
kmo_12 <- psych::KMO(hbat[, ratings_12])
cat("After dropping new_products -> Overall KMO:", round(kmo_12$MSA, 3),
    "| lowest:", names(which.min(kmo_12$MSAi)),
    round(min(kmo_12$MSAi), 3), "\n")

ratings_11 <- setdiff(ratings_12, "price_flexibility")
kmo_11 <- psych::KMO(hbat[, ratings_11])
cat("After dropping price_flexibility -> Overall KMO:", round(kmo_11$MSA, 3),
    "| lowest:", names(which.min(kmo_11$MSAi)),
    round(min(kmo_11$MSAi), 3), "\n")
stopifnot("all 11 remaining MSAs >= 0.50" = all(kmo_11$MSAi >= 0.50))

# 4b. Unrotated vs Varimax rotation on the 11 suitable ratings (4 factors)
p11_none <- psych::principal(hbat[, ratings_11], nfactors = 4, rotate = "none")
p11_vari <- psych::principal(hbat[, ratings_11], nfactors = 4, rotate = "varimax")

print(p11_none$loadings, cutoff = 0.40)
print(p11_vari$loadings, cutoff = 0.40)

# KEY THEOREM: Rotation turns the axes; it NEVER changes total variance
# explained or any variable's communality h^2! Verify it as code:
stopifnot(
  "total variance unchanged by rotation" = isTRUE(all.equal(
    sum(p11_none$communality), sum(p11_vari$communality)
  )),
  "individual communalities unchanged" = isTRUE(all.equal(
    p11_none$communality, p11_vari$communality
  ))
)
cat("Variance explained (11 ratings, 4 factors):",
    round(100 * sum(p11_vari$communality) / length(ratings_11), 1), "%\n")

# SPOT THE CROSS-LOADING: check product_line across RC1..RC4
pl_loadings <- unclass(p11_vari$loadings)["product_line", ]
round(pl_loadings, 3)

# Ratio of the two largest SQUARED loadings (rule of thumb: < 1.5 = cross-loaded)
top2_sq <- sort(pl_loadings^2, decreasing = TRUE)[1:2]
cat("product_line squared-loading ratio:",
    round(top2_sq[1] / top2_sq[2], 2), "(< 1.5 -> cross-loading!)\n")

# 4c. Final clean 10-rating, 4-factor Varimax solution
# (ratings_10 was already defined in Section 1 as ratings_11 minus product_line)
kmo_10 <- psych::KMO(hbat[, ratings_10])
cat("Final 10-rating KMO:", round(kmo_10$MSA, 3), "\n")

p10_vari <- psych::principal(hbat[, ratings_10], nfactors = 4, rotate = "varimax")
print(p10_vari$loadings, cutoff = 0.40)
cat("Final variance explained (10 ratings, 4 factors):",
    round(100 * sum(p10_vari$communality) / length(ratings_10), 1), "%\n")

# Map RC columns to names by marker variable (safe against column/sign swaps!)
raw_load_10 <- unclass(p10_vari$loadings)
raw_scores_10 <- as.matrix(p10_vari$scores)

identify_rc <- function(load_mat, marker) {
  which.max(abs(load_mat[marker, ]))
}

idx_service   <- identify_rc(raw_load_10, "complaint_resolution")
idx_marketing <- identify_rc(raw_load_10, "salesforce_image")
idx_tech      <- identify_rc(raw_load_10, "technical_support")
idx_value     <- identify_rc(raw_load_10, "product_quality")

rc_order <- c(idx_service, idx_marketing, idx_tech, idx_value)
stopifnot("four distinct factors identified" = length(unique(rc_order)) == 4)

factor_names <- c(
  "Postsale Service", "Marketing", "Technical Support", "Product Value"
)
markers <- c(
  "complaint_resolution", "salesforce_image",
  "technical_support", "product_quality"
)

# Flip any factor whose marker loading is negative so higher = better.
load_named <- raw_load_10[, rc_order]
scores_named <- raw_scores_10[, rc_order]
for (j in seq_along(markers)) {
  if (load_named[markers[j], j] < 0) {
    load_named[, j] <- -load_named[, j]
    scores_named[, j] <- -scores_named[, j]
  }
}
colnames(load_named) <- factor_names
colnames(scores_named) <- c(
  "postsale_service", "marketing", "technical_support", "product_value"
)

# Visualise the clean rotated loading structure (simple structure!).
load_plot_df <- load_named |>
  as.data.frame() |>
  rownames_to_column("rating") |>
  pivot_longer(-rating, names_to = "factor", values_to = "loading") |>
  mutate(
    factor = factor(factor, levels = factor_names),
    rating = factor(rating, levels = rev(ratings_10))
  )

ggplot(load_plot_df, aes(factor, rating, fill = loading)) +
  geom_tile(colour = "white") +
  geom_text(aes(label = sprintf("%.2f", loading)), size = 3.2) +
  scale_fill_gradient2(
    low = "#2166AC", mid = "white", high = "#B2182B",
    midpoint = 0, limits = c(-1, 1)
  ) +
  labs(
    title = "Rotated 4-factor loading matrix (10 ratings, 80.6% variance)",
    subtitle = "Each rating loads cleanly on one factor; note pricing is negative on Product Value",
    x = NULL, y = NULL, fill = "Loading"
  )

# [MODIFY / COMPARE] ----------------------------------------------------------
# 1. Oblique rotation (Oblimin): are the four factors actually correlated?
# 2. Common factor analysis (principal axis factoring) vs component analysis:
#    how do communalities (h^2) differ?
# -----------------------------------------------------------------------------
f10_obl <- psych::fa(hbat[, ratings_10], nfactors = 4, rotate = "oblimin", fm = "pa")
cat("Largest factor correlation (Oblimin):",
    round(max(abs(f10_obl$Phi[lower.tri(f10_obl$Phi)])), 3), "\n")
# ~0.30 is modest -> orthogonal Varimax is a clean, defensible simplification.

f10_pa <- psych::fa(hbat[, ratings_10], nfactors = 4, rotate = "varimax", fm = "pa")
tibble(
  rating  = ratings_10,
  h2_pca  = round(p10_vari$communality, 3),
  h2_fa   = round(f10_pa$communality, 3),
  gap     = round(h2_pca - h2_fa, 3)
) |>
  arrange(desc(gap)) |>
  print(n = 10)
# Notice advertising drops from h^2 = 0.585 (PCA) to 0.317 (common factor):
# PCA counted advertising's unique variance as "explained".


# ---- 5. Reliability, Summated Scales & Back to Regression (PRIMM #5) --------
# [PREDICT] -------------------------------------------------------------------
# We build summated scales by averaging each factor's items.
# Product Value has two items: product_quality (+0.89) and
# competitive_pricing (-0.73).
# What will Cronbach's alpha be if we pass them RAW to psych::alpha()?
# -----------------------------------------------------------------------------

# [RUN & SABOTAGE] ------------------------------------------------------------
alpha_service <- psych::alpha(
  hbat[, c("complaint_resolution", "order_billing", "delivery_speed")]
)$total$raw_alpha

alpha_marketing <- psych::alpha(
  hbat[, c("salesforce_image", "e_commerce", "advertising")]
)$total$raw_alpha

alpha_tech <- psych::alpha(
  hbat[, c("technical_support", "warranty_claims")]
)$total$raw_alpha

# SABOTAGE: raw opposite-signed items -> NEGATIVE alpha!
alpha_value_raw <- suppressWarnings(suppressMessages(
  psych::alpha(hbat[, c("product_quality", "competitive_pricing")])$total$raw_alpha
))

# FIX: reverse-score competitive_pricing (10 - rating) prepared in 01_prepare_hbat.R
alpha_value_fixed <- psych::alpha(
  hbat[, c("product_quality", "competitive_pricing_rev")]
)$total$raw_alpha

tibble(
  scale         = c("Postsale Service (3 items)",
                    "Marketing (3 items)",
                    "Technical Support (2 items)",
                    "Product Value - RAW (BUG!)",
                    "Product Value - REVERSED (FIXED)"),
  raw_alpha     = round(c(alpha_service, alpha_marketing, alpha_tech,
                          alpha_value_raw, alpha_value_fixed), 3),
  meets_0_70    = raw_alpha >= 0.70
)
# HONEST REPORTING: even after fixing the sign (-1.329 -> +0.571), Product Value
# stays below 0.70 because it has only two items. Report it transparently!

# Verify that simple summated scales track the formal factor scores closely.
scale_scores <- hbat |>
  transmute(
    postsale_service_scale  = (complaint_resolution + order_billing + delivery_speed) / 3,
    marketing_scale         = (salesforce_image + e_commerce + advertising) / 3,
    technical_support_scale = (technical_support + warranty_claims) / 2,
    product_value_scale     = (product_quality + competitive_pricing_rev) / 2
  )

tibble(
  factor = c("postsale_service", "marketing", "technical_support", "product_value"),
  cor_score_vs_scale = round(c(
    cor(scores_named[, "postsale_service"], scale_scores$postsale_service_scale),
    cor(scores_named[, "marketing"],        scale_scores$marketing_scale),
    cor(scores_named[, "technical_support"], scale_scores$technical_support_scale),
    cor(scores_named[, "product_value"],    scale_scores$product_value_scale)
  ), 3)
)

# Back to Section 1's regression: 4 orthogonal factor scores vs 10 raw ratings!
# Convert scores_named to a tibble with named columns so car::vif() works.
reg_df <- as_tibble(scores_named) |>
  mutate(satisfaction = hbat$satisfaction)

m_fac <- lm(
  satisfaction ~ postsale_service + marketing + technical_support + product_value,
  data = reg_df
)

tidy(m_fac) |>
  filter(term != "(Intercept)") |>
  mutate(vif = as.numeric(car::vif(m_fac)))

tibble(
  model     = c("10 collinear ratings (Section 1)", "4 orthogonal factor scores"),
  r_squared = round(c(summary(m_10)$r.squared, summary(m_fac)$r.squared), 3),
  adj_r2    = round(c(summary(m_10)$adj.r.squared, summary(m_fac)$adj.r.squared), 3),
  max_vif   = round(c(max(car::vif(m_10)), max(car::vif(m_fac))), 3),
  sig_terms = c(
    sum(tidy(m_10)[-1, ]$p.value < 0.05),
    sum(tidy(m_fac)[-1, ]$p.value < 0.05)
  )
)
# Trade-off: R^2 drops modestly (0.795 -> 0.656), but VIF collapses to 1.000
# and every sign makes substantive sense!


# ---- 6. Grouping Customers: Cluster Analysis (PRIMM #6) ---------------------
# PCA/EFA group COLUMNS (variables). Clustering groups ROWS (customers).
# Why NOT cluster on all 13 ratings? Three highly correlated service items
# would silently count "service" three times in Euclidean distance!
# Instead, pick one surrogate per factor plus standalone new_products.

cluster_vars <- c(
  "product_quality", "technical_support", "salesforce_image",
  "new_products", "delivery_speed"
)
z_clust <- hbat[, cluster_vars]

# 6a. Hybrid workflow: Ward's hierarchical tree -> seed k-means centroids
hc_ward <- hclust(dist(z_clust), method = "ward.D2")
plot(
  hc_ward, labels = FALSE, hang = -1,
  main = "Ward's hierarchical clustering (5 surrogate ratings)",
  xlab = "HBAT customers", sub = ""
)
rect.hclust(hc_ward, k = 3, border = "#B2182B")

cl_ward_3 <- cutree(hc_ward, k = 3)
ward_centers_3 <- z_clust |>
  mutate(cluster = cl_ward_3) |>
  group_by(cluster) |>
  summarise(across(everything(), mean), .groups = "drop") |>
  select(-cluster)

km_hybrid <- kmeans(z_clust, centers = ward_centers_3)
cat("Cluster sizes (Ward -> k-means, k = 3):\n")
print(table(km_hybrid$cluster))
cat("Customers reassigned by k-means step:", sum(cl_ward_3 != km_hybrid$cluster), "\n")

# [MODIFY / SABOTAGE] ---------------------------------------------------------
# Why does `nstart` matter? Run k-means with nstart = 1 across 5 seeds vs
# nstart = 50. Watch the within-cluster sum of squares jump around!
# -----------------------------------------------------------------------------
nstart_demo <- map_dbl(1:5, \(s) {
  set.seed(s)
  kmeans(z_clust, centers = 3, nstart = 1)$tot.withinss
})
set.seed(901)
best_50 <- kmeans(z_clust, centers = 3, nstart = 50)$tot.withinss
cat("WSS with nstart = 1 (5 seeds):", paste(round(nstart_demo, 1), collapse = ", "), "\n")
cat("WSS with nstart = 50         :", round(best_50, 1), "\n")

# 6b. Elbow and average silhouette diagnostics (k = 1..7)
k_diag <- map_dfr(1:7, \(k) {
  set.seed(901)
  km_k <- kmeans(z_clust, centers = k, nstart = 50)
  avg_sil <- if (k == 1) {
    NA_real_
  } else {
    mean(cluster::silhouette(km_k$cluster, dist(z_clust))[, 3])
  }
  tibble(k = k, tot_withinss = km_k$tot.withinss, mean_silhouette = avg_sil)
})
print(k_diag)

ggplot(k_diag, aes(k, tot_withinss)) +
  geom_line(colour = "steelblue", linewidth = 0.9) +
  geom_point(size = 2.8, colour = "steelblue") +
  scale_x_continuous(breaks = 1:7) +
  labs(
    title = "k-means elbow plot (5 surrogate ratings)",
    subtitle = "Smooth bend with no sharp elbow — typical of survey continuums",
    x = "Number of clusters (k)",
    y = "Total within-cluster sum of squares"
  )

sil_hybrid <- mean(cluster::silhouette(km_hybrid$cluster, dist(z_clust))[, 3])
cat("Mean silhouette (Ward -> k-means, k = 3):", round(sil_hybrid, 3), "\n")
# Rule of thumb: > 0.50 clear structure, < 0.25 weak structure.
# HONEST FINDING: HBAT is a continuum, not sharply separated islands.

# 6c. Profile and externally validate on variables NOT used to cluster
hbat_seg <- hbat |>
  mutate(segment = factor(km_hybrid$cluster))

hbat_seg |>
  group_by(segment) |>
  summarise(
    n = n(),
    across(
      c(all_of(cluster_vars), satisfaction, purchase_level, likely_to_recommend),
      \(x) round(mean(x), 2)
    ),
    .groups = "drop"
  ) |>
  print(width = Inf)

# ANOVA p-values on held-out outcomes
c(
  satisfaction_p        = summary(aov(satisfaction ~ segment, hbat_seg))[[1]][1, 5],
  purchase_level_p      = summary(aov(purchase_level ~ segment, hbat_seg))[[1]][1, 5],
  likely_to_recommend_p = summary(aov(likely_to_recommend ~ segment, hbat_seg))[[1]][1, 5]
) |>
  round(3)

# Cross-tabs with profile variables (watch Segment 2!)
table(segment = hbat_seg$segment, region = hbat_seg$region)
table(segment = hbat_seg$segment, customer_type = hbat_seg$customer_type)


# ---- 7. Capstone Phase 2 Bridge: Monthly Stress Index (PRIMM #7) ------------
# Transfer from 100 customers x 10 ratings -> 120 months x 5 stress indicators.
# One hidden AR(1) factor (phi = 0.85) drives 5 standardised indicators with
# different strengths (0.9, 0.8, 0.7, 0.6, 0.3). Pretend we cannot see it!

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

# [PREDICT] -------------------------------------------------------------------
# All five indicators are positively driven by stress (high VIX = high stress).
# When we run `prcomp(macro_sim[, -1], scale. = TRUE)`, will high-stress months
# automatically get POSITIVE PC1 scores?
# -----------------------------------------------------------------------------

# [RUN & INVESTIGATE — THE SIGN-FLIP TRAP!] -----------------------------------
pc_macro <- prcomp(macro_sim |> select(-month), scale. = TRUE)
cat("PC1 variance share:", round(100 * pc_macro$sdev[1]^2 / 5, 1), "%\n")
cat("RAW PC1 loadings:\n")
round(get_pca_loadings(pc_macro)[, 1], 3)

# EVERY SINGLE LOADING IS NEGATIVE! Mathematically, if v is an eigenvector,
# then -v is an equally valid eigenvector. Without an anchor, PC1 labels the
# CALMEST months as crisis peaks!
pc1_raw <- pc_macro$x[, 1]
pc1_aligned <- if (cor(pc1_raw, macro_sim$vix_z) < 0) -pc1_raw else pc1_raw
stopifnot("PC1 sign aligned with VIX" = cor(pc1_aligned, macro_sim$vix_z) > 0)

# Standardise both indices so they sit on the same unit scale for comparison.
z_avg <- rowMeans(scale(macro_sim |> select(-month)))
stress_df <- macro_sim |>
  mutate(
    true_latent  = as.numeric(scale(latent_stress)),
    pca_index    = as.numeric(scale(pc1_aligned)),
    z_avg_index  = as.numeric(scale(z_avg))
  )

tibble(
  comparison = c(
    "cor(PC1 index, true latent stress)",
    "cor(Equal z-avg, true latent stress)",
    "cor(PC1 index, Equal z-avg)"
  ),
  r = round(c(
    cor(stress_df$pca_index, stress_df$true_latent),
    cor(stress_df$z_avg_index, stress_df$true_latent),
    cor(stress_df$pca_index, stress_df$z_avg_index)
  ), 3)
)

stress_long <- stress_df |>
  select(month, true_latent, pca_index, z_avg_index) |>
  pivot_longer(-month, names_to = "series", values_to = "value") |>
  mutate(series = case_match(
    series,
    "true_latent" ~ "Hidden latent factor",
    "pca_index"   ~ "PCA index (PC1, sign-aligned)",
    "z_avg_index" ~ "Equal-weight z-average"
  ))

ggplot(stress_long, aes(month, value, colour = series)) +
  geom_line(linewidth = 0.85, alpha = 0.9) +
  labs(
    title = "Capstone Phase 2 bridge: PCA recovers a hidden monthly stress factor",
    subtitle = "Check PC1 sign against VIX and compare against the simple z-average baseline",
    x = NULL, y = "Standardised index", colour = NULL
  ) +
  theme(legend.position = "bottom")

# Leave-one-indicator-out stability check (directly required in Capstone Phase 2!)
stress_cols <- c("vix_z", "oil_vol_z", "gscpi_z", "usd_z", "food_z")
loo_stability <- map_dfr(stress_cols, \(dropped) {
  keep <- setdiff(stress_cols, dropped)
  pc_sub <- prcomp(macro_sim[, keep], scale. = TRUE)
  s_sub <- pc_sub$x[, 1]
  # Anchor sign to the first remaining indicator (all point positively to stress).
  if (cor(s_sub, macro_sim[[keep[1]]]) < 0) s_sub <- -s_sub
  tibble(
    dropped_indicator = dropped,
    pc1_var_pct       = round(100 * pc_sub$sdev[1]^2 / length(keep), 1),
    cor_with_full_pc1 = round(cor(s_sub, pc1_aligned), 3)
  )
})
print(loo_stability)
# If cor_with_full_pc1 stays high (> 0.95) after dropping any one series,
# your stress index is broad and robust — not controlled by a single indicator!

# [MAKE] ----------------------------------------------------------------------
# Next steps:
#   1. Audit `workshops/workshop-02/02_audit_buggy_pca.R` (6 silent AI bugs!).
#   2. Complete `workshops/workshop-02/exercises.qmd` (including a Parsons
#      reordering task and a transfer PCA on Workshop 1's global development data).
#   3. Build your own reproducible report from `workshops/workshop-02/report.qmd`.
# -----------------------------------------------------------------------------
