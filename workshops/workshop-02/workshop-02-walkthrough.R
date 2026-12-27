# =============================================================================
#  WORKSHOP 2 — PCA, FACTOR ANALYSIS & CLUSTERING IN R
#  BINF 901 Advanced Data Analysis · GIU · Winter 2026
#
#  Dataset : HBAT B2B customer survey (100 customers x 13 perception ratings)
#            + a small 120-month simulation for the Capstone stress index
#  Input   : data/processed/workshop-02/hbat_clean.rds
# =============================================================================
#
#  HOW TO RUN THIS SCRIPT
#  ----------------------
#  * Run ONE line at a time: Ctrl + Enter (Mac: Cmd + Return).
#  * Clickable outline in RStudio: Ctrl + Shift + O (Mac: Cmd + Shift + O).
#  * Every section starts with "WHY THIS STEP" so you see the reason before
#    the code. Every new R function is explained right where it first appears.
# =============================================================================


# ---- 0. Packages and data ---------------------------------------------------
# Each library() call loads one box of extra tools for this session:
library(tidyverse)   # data cleaning, tables (tibbles), and ggplot2 charts
library(here)        # builds file paths starting from the project folder
library(psych)       # KMO, Bartlett test, factor analysis, Cronbach's alpha
library(cluster)     # silhouette() to check how cleanly clusters separate
library(car)         # vif() to measure overlap between regression predictors
library(broom)       # tidy() to print regression results as a neat table

# Note: both `psych` and `ggplot2` have a function named alpha().
# We always write psych::alpha() so R picks the reliability version.

theme_set(theme_minimal(base_size = 12))

# Build the clean HBAT file first if it does not exist yet.
clean_file <- here("data", "processed", "workshop-02", "hbat_clean.rds")
if (!file.exists(clean_file)) {
  source(here("workshops", "workshop-02", "01_prepare_hbat.R"))
}
hbat <- readRDS(clean_file)

# Store the 13 customer rating column names once so we never retype them.
all_13_ratings <- c(
  "product_quality", "e_commerce", "technical_support",
  "complaint_resolution", "advertising", "product_line",
  "salesforce_image", "competitive_pricing", "warranty_claims",
  "new_products", "order_billing", "price_flexibility", "delivery_speed"
)

# Same 13 ratings, ordered visually so related items sit next to each other.
ratings_visual_order <- c(
  "complaint_resolution", "delivery_speed", "order_billing",
  "salesforce_image", "e_commerce", "advertising",
  "technical_support", "warranty_claims",
  "product_quality", "competitive_pricing",
  "product_line", "price_flexibility", "new_products"
)

glimpse(hbat)


# ---- 1. Why do we need PCA? Overlapping ratings break regression ------------
# WHY THIS STEP:
#   Management wants to know: "What drives customer satisfaction?"
#   The natural first try is to put the ratings straight into a regression.
#   Let's check first whether those ratings overlap with one another.

# FUNCTION: cor() calculates the correlation (-1 to +1) between every pair.
rating_correlations <- cor(hbat[, ratings_visual_order])

# Turn the square table into long format so ggplot2 can draw a heatmap.
heatmap_data <- rating_correlations |>
  as.data.frame() |>
  rownames_to_column("rating_x") |>
  pivot_longer(-rating_x, names_to = "rating_y", values_to = "correlation") |>
  mutate(
    rating_x = factor(rating_x, levels = ratings_visual_order),
    rating_y = factor(rating_y, levels = rev(ratings_visual_order))
  )

ggplot(heatmap_data, aes(rating_x, rating_y, fill = correlation)) +
  geom_tile(colour = "white") +
  geom_text(aes(label = sprintf("%.2f", correlation)), size = 2.5) +
  scale_fill_gradient2(
    low = "#2166AC", mid = "white", high = "#B2182B",
    midpoint = 0, limits = c(-1, 1)
  ) +
  labs(
    title = "Correlations among the 13 HBAT customer ratings",
    subtitle = "Red blocks show groups of ratings that move together",
    x = NULL, y = NULL, fill = "r"
  ) +
  theme(axis.text.x = element_text(angle = 40, hjust = 1))

# Look at two very strong pairs:
round(rating_correlations["complaint_resolution", "delivery_speed"], 3)
round(rating_correlations["e_commerce", "salesforce_image"], 3)

# Pause and guess:
#   On its own, e_commerce correlates POSITIVELY (+0.28) with satisfaction.
#   If we put 10 ratings into one regression together, will e_commerce stay
#   positive, or could overlap flip its sign?
round(cor(hbat$e_commerce, hbat$satisfaction), 3)

ten_ratings <- setdiff(
  all_13_ratings,
  c("new_products", "price_flexibility", "product_line")
)

# FUNCTION: lm() fits an ordinary least squares (OLS) regression.
# `satisfaction ~ .` means "predict satisfaction using all other columns".
reg_ten_data <- select(hbat, satisfaction, all_of(ten_ratings))
reg_ten_ratings <- lm(satisfaction ~ ., data = reg_ten_data)

# MULTICOLLINEARITY: when predictors overlap so much that regression struggles
#   to tell which one deserves the credit.
# VIF (Variance Inflation Factor): how much overlap inflates a coefficient's
#   variance. 1 = no overlap, > 5 = warning, > 10 = serious problem.
# FUNCTION: car::vif() computes VIF for each predictor in a regression.
# FUNCTION: tidy() turns the regression output into a clean table.
reg_ten_table <- tidy(reg_ten_ratings) |>
  filter(term != "(Intercept)") |>
  mutate(
    cor_with_satisfaction = round(sapply(hbat[, term], cor, hbat$satisfaction), 3),
    vif = round(as.numeric(car::vif(reg_ten_ratings)), 2)
  ) |>
  select(term, cor_with_satisfaction, estimate, statistic, p.value, vif)

print(reg_ten_table, n = 10)
cat("R-squared (10 ratings):", round(summary(reg_ten_ratings)$r.squared, 3), "\n")

# What went wrong?
#   e_commerce flipped from +0.28 (alone) to -0.42 (inside the regression),
#   even though its VIF is only 2.73! Because it moves with salesforce_image
#   (r = 0.79), the model cannot cleanly separate them.
#   TAKEAWAY: we need to combine overlapping ratings BEFORE regressing.


# ---- 2. How PCA works (start with just 2 ratings) ---------------------------
# WHY THIS STEP:
#   Before compressing 13 ratings at once, let's watch PCA merge just TWO
#   closely linked ratings: complaint_resolution and delivery_speed (r = 0.87).
#
# FOUR WORDS IN PLAIN ENGLISH:
#   * Eigenvalue   : how many original variables' worth of information one
#                    new axis (component) carries. With 2 standardised
#                    ratings, total information = 2.0.
#   * Weight       : the recipe numbers that combine the ratings into the
#     (eigenvector)  new axis. (In R, stored inside $rotation.)
#   * Loading      : the simple correlation (-1 to +1) between each rating
#                    and the new axis. Calculated as weight * sqrt(eigenvalue).
#                    This is the number we read to understand what an axis means.
#   * Score        : each customer's single new number along that axis ($x).

two_ratings <- select(hbat, complaint_resolution, delivery_speed)
pair_correlation <- cor(two_ratings$complaint_resolution, two_ratings$delivery_speed)

# FUNCTION: prcomp() runs Principal Component Analysis (PCA).
#   scale. = TRUE puts every column on the same footing (mean 0, SD 1) first.
pca_two_ratings <- prcomp(two_ratings, scale. = TRUE)

# Eigenvalues = squared standard deviations ($sdev^2).
two_eigenvalues <- pca_two_ratings$sdev^2

tibble(
  component = c("PC1", "PC2"),
  eigenvalue = round(two_eigenvalues, 3),
  percent_of_info = round(100 * two_eigenvalues / sum(two_eigenvalues), 1),
  formula_check = round(c(1 + pair_correlation, 1 - pair_correlation), 3)
)
# PC1 alone captures 1.87 out of 2.0 units (93.3%)! One number does the job of two.

# Weights (eigenvectors): roughly 0.71 of each rating (equal mix -> 45-degree line).
round(pca_two_ratings$rotation, 3)

# Loadings: correlation of each rating with PC1 (weight * SD of PC1).
pc1_loadings_two <- pca_two_ratings$rotation[, 1] * pca_two_ratings$sdev[1]
round(pc1_loadings_two, 3)

# Flip the sign if R happened to point PC1 backwards, so higher = better service.
pc1_service_score <- pca_two_ratings$x[, 1]
if (cor(pc1_service_score, two_ratings$complaint_resolution) < 0) {
  pc1_service_score <- -pc1_service_score
}

# See three example customers and their new combined score:
hbat |>
  select(id, complaint_resolution, delivery_speed) |>
  mutate(pc1_score = round(pc1_service_score, 2)) |>
  filter(id %in% c(2, 3, 4))

# Draw the 2D scatter plot with the PC1 diagonal line.
two_ratings_scaled <- two_ratings |>
  mutate(
    complaint_z = as.numeric(scale(complaint_resolution)),
    delivery_z  = as.numeric(scale(delivery_speed))
  )

pc1_slope <- pca_two_ratings$rotation["delivery_speed", 1] /
  pca_two_ratings$rotation["complaint_resolution", 1]

ggplot(two_ratings_scaled, aes(complaint_z, delivery_z)) +
  geom_point(colour = "grey30", alpha = 0.75, size = 2.2) +
  geom_abline(intercept = 0, slope = pc1_slope, colour = "#B2182B", linewidth = 1.1) +
  coord_equal() +
  labs(
    title = "PCA on two correlated ratings (r = 0.87)",
    subtitle = "The red line (PC1) captures 93.3% of the spread in one single number",
    x = "Complaint Resolution (standardised)",
    y = "Delivery Speed (standardised)"
  )


# ---- 3. PCA on all 13 ratings (and why scaling matters) ---------------------
# WHY THIS STEP:
#   Now we apply the exact same PCA to all 13 ratings to see how many
#   components are worth keeping.

pca_all_ratings <- prcomp(hbat[, all_13_ratings], scale. = TRUE)
all_eigenvalues <- pca_all_ratings$sdev^2

variance_table <- tibble(
  component = 1:13,
  eigenvalue = all_eigenvalues,
  percent_each = 100 * all_eigenvalues / sum(all_eigenvalues),
  percent_total = cumsum(percent_each)
)
print(variance_table, n = 13)

# SCREE PLOT: a line chart of eigenvalues from largest to smallest.
#   Look for the "elbow" where the drop flattens out (like rubble at a cliff).
#   The dashed red line at 1 marks Kaiser's rule: keep components carrying
#   at least 1 original variable's worth of information.
ggplot(variance_table, aes(component, eigenvalue)) +
  geom_line(colour = "steelblue", linewidth = 0.9) +
  geom_point(colour = "steelblue", size = 2.8) +
  geom_hline(yintercept = 1, linetype = "dashed", colour = "#B2182B") +
  scale_x_continuous(breaks = 1:13) +
  labs(
    title = "Scree plot for all 13 HBAT ratings",
    subtitle = "5 components sit above 1, though PC5 barely passes (1.005)",
    x = "Component number",
    y = "Eigenvalue (variables' worth of info)"
  )

# Look at the loadings (correlations with each component) for PC1-PC5.
# FUNCTION: psych::principal() runs PCA and prints clean loading tables.
five_pcs_unrotated <- psych::principal(
  hbat[, all_13_ratings],
  nfactors = 5,
  rotate = "none"
)
print(five_pcs_unrotated$loadings, cutoff = 0.40)

# Look closely at two problems:
#   1. PC5 (eigenvalue = 1.005) is just `new_products` alone (0.97)! A
#      component copied from one variable is not a shared group.
#   2. e_commerce spreads across several components, making them hard to name.

# Try breaking it: what happens if we forget `scale. = TRUE`?
# Note: prcomp() DEFAULTS to scale. = FALSE! Even when every rating is 0-10,
# their spreads (SDs) differ — competitive_pricing is over twice as wide as
# e_commerce, so it dominates unscaled PCA.
rating_spreads <- sapply(hbat[, all_13_ratings], sd)
round(sort(rating_spreads, decreasing = TRUE), 2)

pca_no_scaling <- prcomp(hbat[, all_13_ratings], scale. = FALSE)

tibble(
  rating = all_13_ratings,
  sd_raw = round(rating_spreads, 2),
  weight_scaled = round(abs(pca_all_ratings$rotation[, 1]), 3),
  weight_no_scale = round(abs(pca_no_scaling$rotation[, 1]), 3)
) |>
  arrange(desc(weight_no_scale)) |>
  head(6)
# competitive_pricing jumps to #1 purely because it has the widest spread!
# Always write `scale. = TRUE` explicitly and exclude IDs and outcomes.


# ---- 4. Making dimensions nameable: KMO, cleanup & rotation -----------------
# WHY THIS STEP:
#   PCA gave us a compact summary, but mixed components are hard to explain
#   to managers. Factor analysis checks which ratings actually belong
#   together (drop lone wolves), then rotates the axes so each rating lines
#   up cleanly with one nameable group.

# 4a. Do the ratings share enough common ground?
# FUNCTION: psych::cortest.bartlett() checks whether correlations are all zero.
#   A tiny p-value (< 0.05) means "yes, there is real overlap to summarise".
bartlett_check <- psych::cortest.bartlett(
  cor(hbat[, all_13_ratings]),
  n = nrow(hbat)
)
cat("Bartlett test: chi-squared =", round(bartlett_check$chisq, 1),
    "| p =", format.pval(bartlett_check$p.value, digits = 2), "\n")

# KMO (Kaiser-Meyer-Olkin): a 0-to-1 "teamwork score" for the whole set.
#   MSA is the same score for each single rating. Drop anything below 0.50,
#   ONE AT A TIME (because removing one changes everyone else's score!).
# FUNCTION: psych::KMO() prints overall KMO ($MSA) and per-item scores ($MSAi).
kmo_13 <- psych::KMO(hbat[, all_13_ratings])
cat("13 ratings -> overall KMO:", round(kmo_13$MSA, 3), "\n")
round(sort(kmo_13$MSAi), 3)

# Drop the lowest lone wolf: new_products (0.314), then recheck.
twelve_ratings <- setdiff(all_13_ratings, "new_products")
kmo_12 <- psych::KMO(hbat[, twelve_ratings])
cat("12 ratings -> overall KMO:", round(kmo_12$MSA, 3),
    "| lowest:", names(which.min(kmo_12$MSAi)),
    round(min(kmo_12$MSAi), 3), "\n")

# Drop the next lone wolf: price_flexibility (0.444), then recheck.
eleven_ratings <- setdiff(twelve_ratings, "price_flexibility")
kmo_11 <- psych::KMO(hbat[, eleven_ratings])
cat("11 ratings -> overall KMO:", round(kmo_11$MSA, 3),
    "| lowest:", names(which.min(kmo_11$MSAi)),
    round(min(kmo_11$MSAi), 3), "\n")
stopifnot("all 11 remaining items pass MSA >= 0.50" = all(kmo_11$MSAi >= 0.50))

# 4b. Rotate the 4 components so each rating belongs to ONE group.
# VARIMAX ROTATION: imagine turning a camera to view the same cloud of points
#   from a clearer angle. The dots never move, so total variance explained
#   stays EXACTLY the same — only the labels become crisp and nameable.
factors_11_unrotated <- psych::principal(
  hbat[, eleven_ratings], nfactors = 4, rotate = "none"
)
factors_11_rotated <- psych::principal(
  hbat[, eleven_ratings], nfactors = 4, rotate = "varimax"
)

# Confirm rotation did not change total variance explained (still 79.6%).
stopifnot(
  "rotation keeps total variance identical" = isTRUE(all.equal(
    sum(factors_11_unrotated$communality),
    sum(factors_11_rotated$communality)
  ))
)

print(factors_11_rotated$loadings, cutoff = 0.40)

# CROSS-LOADING: a rating stuck between two groups.
#   product_line loads on both RC1 (0.591) and RC4 (0.642).
#   Rule of thumb: square the two loadings and divide larger / smaller.
#   Below 1.5 means it is genuinely split -> drop it and rerun.
product_line_ratio <- (0.642^2) / (0.591^2)
cat("product_line squared-loading ratio:", round(product_line_ratio, 2),
    "(< 1.5, so drop it)\n")

# 4c. Final clean 4-factor solution on the 10 remaining ratings
final_four_factors <- psych::principal(
  hbat[, ten_ratings], nfactors = 4, rotate = "varimax"
)
print(final_four_factors$loadings, cutoff = 0.40)
cat("Total variance explained (10 ratings, 4 factors):",
    round(100 * sum(final_four_factors$communality) / length(ten_ratings), 1), "%\n")

# Draw a simple heatmap of the final rotated loadings.
# Our 4 clear factor names:
#   RC1 = Postsale Service  (complaint_resolution, delivery_speed, order_billing)
#   RC2 = Marketing         (salesforce_image, e_commerce, advertising)
#   RC3 = Technical Support (technical_support, warranty_claims)
#   RC4 = Product Value     (product_quality +, competitive_pricing -)
stopifnot(
  "RC1 is Postsale Service" = which.max(abs(final_four_factors$loadings["complaint_resolution", ])) == 1
)

final_loading_table <- final_four_factors$loadings[, 1:4] |>
  as.data.frame() |>
  rename(
    `Postsale Service`  = RC1,
    `Marketing`         = RC2,
    `Technical Support` = RC3,
    `Product Value`     = RC4
  ) |>
  rownames_to_column("rating") |>
  pivot_longer(-rating, names_to = "factor", values_to = "loading") |>
  mutate(
    factor = factor(factor, levels = c(
      "Postsale Service", "Marketing", "Technical Support", "Product Value"
    )),
    rating = factor(rating, levels = rev(ten_ratings))
  )

ggplot(final_loading_table, aes(factor, rating, fill = loading)) +
  geom_tile(colour = "white") +
  geom_text(aes(label = sprintf("%.2f", loading)), size = 3.2) +
  scale_fill_gradient2(
    low = "#2166AC", mid = "white", high = "#B2182B",
    midpoint = 0, limits = c(-1, 1)
  ) +
  labs(
    title = "Final 4-factor loadings (10 ratings, 80.6% variance explained)",
    subtitle = "Each rating belongs cleanly to one column; pricing is negative on Product Value",
    x = NULL, y = NULL, fill = "Loading"
  )

# Quick double-check: does allowing factors to correlate (Oblimin) or using
# common factor analysis (psych::fa) change our story?
# FUNCTION: psych::fa() models SHARED variance only (communality h^2),
#   leaving out each rating's own noise.
oblique_factor_model <- psych::fa(
  hbat[, ten_ratings], nfactors = 4, rotate = "oblimin", fm = "pa"
)
# Do I really need to force the factors to be uncorrelated with Varimax?
cat("Largest correlation between factors (Oblimin):",
    round(max(abs(oblique_factor_model$Phi[lower.tri(oblique_factor_model$Phi)])), 3),
    "(modest, so Varimax is fine)\n")

# Does removing each rating's random noise change which ratings group together?
common_factor_model <- psych::fa(
  hbat[, ten_ratings], nfactors = 4, rotate = "varimax", fm = "pa"
)
tibble(
  rating = ten_ratings,
  shared_var_pca = round(final_four_factors$communality, 3),
  shared_var_efa = round(common_factor_model$communality, 3)
)
# Same 4 groups; common factor analysis just removes each rating's own noise.


# ---- 5. Check reliability & fix our Section 1 regression --------------------
# WHY THIS STEP:
#   Now that we have 4 named groups, let's check whether the ratings inside
#   each group agree with each other, and then re-run Section 1's regression
#   using the 4 clean factor scores.

# CRONBACH'S ALPHA: a consistency check for a group of items.
#   0.70 or higher is the usual bar.
# FUNCTION: psych::alpha() computes Cronbach's alpha ($total$raw_alpha).
alpha_service <- psych::alpha(
  hbat[, c("complaint_resolution", "order_billing", "delivery_speed")]
)$total$raw_alpha

alpha_marketing <- psych::alpha(
  hbat[, c("salesforce_image", "e_commerce", "advertising")]
)$total$raw_alpha

alpha_tech <- psych::alpha(
  hbat[, c("technical_support", "warranty_claims")]
)$total$raw_alpha

# Pause and guess:
#   In Product Value, product_quality loads +0.89 and competitive_pricing
#   loads -0.73. What happens to Cronbach's alpha if we pass them raw?
alpha_value_raw <- suppressWarnings(suppressMessages(
  psych::alpha(hbat[, c("product_quality", "competitive_pricing")])$total$raw_alpha
))

# Fix: reverse-score competitive_pricing (10 - rating) so both point the same way!
alpha_value_fixed <- psych::alpha(
  hbat[, c("product_quality", "competitive_pricing_rev")]
)$total$raw_alpha

tibble(
  scale = c(
    "Postsale Service (3 items)",
    "Marketing (3 items)",
    "Technical Support (2 items)",
    "Product Value - RAW (opposite signs!)",
    "Product Value - REVERSED (fixed)"
  ),
  cronbach_alpha = round(c(
    alpha_service, alpha_marketing, alpha_tech,
    alpha_value_raw, alpha_value_fixed
  ), 3)
)
# Even after fixing the sign (-1.33 -> +0.57), Product Value stays below 0.70
# because it has only 2 items. Always report that honestly!

# Re-run Section 1's satisfaction regression using the 4 clean factor scores.
# Convert scores to a tibble with plain names so car::vif() works smoothly.
factor_scores <- as_tibble(final_four_factors$scores) |>
  rename(
    postsale_service  = RC1,
    marketing         = RC2,
    technical_support = RC3,
    product_value     = RC4
  )

factor_reg_data <- factor_scores |>
  mutate(satisfaction = hbat$satisfaction)

reg_four_factors <- lm(satisfaction ~ ., data = factor_reg_data)

tidy(reg_four_factors) |>
  filter(term != "(Intercept)") |>
  mutate(vif = round(as.numeric(car::vif(reg_four_factors)), 2))

# Side-by-side comparison with Section 1:
tibble(
  model = c("10 overlapping ratings (Section 1)", "4 clean factor scores"),
  r_squared = round(c(summary(reg_ten_ratings)$r.squared,
                      summary(reg_four_factors)$r.squared), 3),
  highest_vif = round(c(max(car::vif(reg_ten_ratings)),
                        max(car::vif(reg_four_factors))), 2),
  significant_predictors = c(
    sum(tidy(reg_ten_ratings)[-1, ]$p.value < 0.05),
    sum(tidy(reg_four_factors)[-1, ]$p.value < 0.05)
  )
)
# We trade a small drop in R-squared (0.795 -> 0.656) for ZERO overlap
# (every VIF = 1.00) and clear, believable effects with no sign flips!


# ---- 6. Grouping customers instead of ratings (Clustering) ------------------
# WHY THIS STEP:
#   Sections 2-5 grouped COLUMNS (ratings). Management's second question
#   groups ROWS (customers): "Are there distinct types of customers?"

# Pick ONE representative rating per factor plus lone-wolf new_products.
# Why not all 13 ratings? Because 3 correlated service items would secretly
# count "service" three times when measuring how close two customers are!
clustering_vars <- c(
  "product_quality", "technical_support", "salesforce_image",
  "new_products", "delivery_speed"
)
customer_clustering_data <- hbat[, clustering_vars]

# Step A: Hierarchical clustering (builds a family tree from the bottom up).
# FUNCTION: dist() measures straight-line distance between every pair of customers.
# FUNCTION: hclust(..., method = "ward.D2") merges the closest pair step by step.
customer_tree <- hclust(dist(customer_clustering_data), method = "ward.D2")
plot(
  customer_tree, labels = FALSE, hang = -1,
  main = "Customer tree (Ward's method, 5 ratings)",
  xlab = "HBAT customers", sub = ""
)
rect.hclust(customer_tree, k = 3, border = "#B2182B")

# Step B: Cut the tree into 3 starting groups, then refine with k-means.
# FUNCTION: cutree() slices the tree into k groups.
# FUNCTION: kmeans() moves customers to their nearest group centre until stable.
starting_groups <- cutree(customer_tree, k = 3)

starting_centres <- customer_clustering_data |>
  mutate(group = starting_groups) |>
  group_by(group) |>
  summarise(across(everything(), mean), .groups = "drop") |>
  select(-group)

customer_segments <- kmeans(customer_clustering_data, centers = starting_centres)
cat("Segment sizes:", table(customer_segments$cluster), "\n")
cat("Customers who switched groups in k-means:",
    sum(starting_groups != customer_segments$cluster), "\n")

# How well separated are the groups?
# SILHOUETTE: scores each customer from -1 to +1.
#   > 0.50 = clear groups, 0.25-0.50 = weak-to-moderate, < 0.25 = blurry overlap.
# FUNCTION: cluster::silhouette() computes that fit score for every customer.
elbow_results <- tibble()
for (k in 2:6) {
  set.seed(901)
  temp_km <- kmeans(customer_clustering_data, centers = k, nstart = 50)
  avg_sil <- mean(cluster::silhouette(temp_km$cluster, dist(customer_clustering_data))[, 3])
  elbow_results <- bind_rows(
    elbow_results,
    tibble(k = k, within_spread = round(temp_km$tot.withinss, 1), mean_silhouette = round(avg_sil, 3))
  )
}
elbow_results

segment_sil <- mean(
  cluster::silhouette(customer_segments$cluster, dist(customer_clustering_data))[, 3]
)
cat("Our 3 segments' mean silhouette:", round(segment_sil, 3), "\n")
# Honest finding: silhouettes around 0.20 mean customers form a smooth
# continuum — useful practical groups, NOT sharply separated natural tribes!

# Validate on variables NOT used to build the groups!
# FUNCTION: aov() checks whether group averages differ more than random noise.
hbat_with_segments <- hbat |>
  mutate(segment = factor(customer_segments$cluster))

hbat_with_segments |>
  group_by(segment) |>
  summarise(
    customers = n(),
    avg_quality = round(mean(product_quality), 2),
    avg_new_products = round(mean(new_products), 2),
    avg_satisfaction = round(mean(satisfaction), 2),
    avg_recommend = round(mean(likely_to_recommend), 2),
    avg_purchase_pct = round(mean(purchase_level), 1),
    .groups = "drop"
  )

cat("ANOVA p-values -> satisfaction:",
    round(summary(aov(satisfaction ~ segment, hbat_with_segments))[[1]][1, 5], 3),
    "| likely_to_recommend:",
    round(summary(aov(likely_to_recommend ~ segment, hbat_with_segments))[[1]][1, 5], 3),
    "\n")

# Cross-tab with region: notice ALL 27 customers in Segment 2 are abroad!
table(segment = hbat_with_segments$segment, region = hbat_with_segments$region)


# ---- 7. Bridge to the Capstone: Monthly economic stress index ---------------
# WHY THIS STEP:
#   Your Capstone Phase 2 applies PCA to monthly economic indicators instead
#   of customer ratings — to combine 5 noisy series into 1 stress signal.
#   There is one classic catch in PCA that trips people up: the SIGN!

set.seed(901)
n_months <- 120
hidden_stress <- as.numeric(
  arima.sim(model = list(ar = 0.85), n = n_months, sd = sqrt(1 - 0.85^2))
)

monthly_stress_data <- tibble(
  month     = seq.Date(as.Date("2015-01-01"), by = "month", length.out = n_months),
  vix_z     = 0.90 * hidden_stress + rnorm(n_months, 0, sqrt(1 - 0.90^2)),
  oil_vol_z = 0.80 * hidden_stress + rnorm(n_months, 0, sqrt(1 - 0.80^2)),
  gscpi_z   = 0.70 * hidden_stress + rnorm(n_months, 0, sqrt(1 - 0.70^2)),
  usd_z     = 0.60 * hidden_stress + rnorm(n_months, 0, sqrt(1 - 0.60^2)),
  food_z    = 0.30 * hidden_stress + rnorm(n_months, 0, sqrt(1 - 0.30^2))
)

indicator_names <- c("vix_z", "oil_vol_z", "gscpi_z", "usd_z", "food_z")
stress_pca <- prcomp(monthly_stress_data[, indicator_names], scale. = TRUE)

cat("PC1 explains:", round(100 * stress_pca$sdev[1]^2 / 5, 1), "% of variance\n")

# Pause and guess: high VIX means high stress. Will PC1 automatically be
# POSITIVE in high-stress months?
raw_pc1_loadings <- stress_pca$rotation[, 1] * stress_pca$sdev[1]
round(raw_pc1_loadings, 3)

# Every loading came out NEGATIVE! PCA does not care whether an axis points
# up or down. ALWAYS anchor the sign to a clear indicator like VIX:
stress_index <- stress_pca$x[, 1]
if (cor(stress_index, monthly_stress_data$vix_z) < 0) {
  stress_index <- -stress_index
}
stopifnot("higher stress_index moves with higher VIX" =
            cor(stress_index, monthly_stress_data$vix_z) > 0)

# Compare PCA index against the simple equal-weight average of z-scores.
equal_weight_index <- rowMeans(scale(monthly_stress_data[, indicator_names]))

tibble(
  check = c(
    "PCA index vs hidden stress",
    "Simple average vs hidden stress",
    "PCA index vs simple average"
  ),
  correlation = round(c(
    cor(stress_index, hidden_stress),
    cor(equal_weight_index, hidden_stress),
    cor(stress_index, equal_weight_index)
  ), 3)
)

# Stability check: drop ONE indicator at a time and see if PC1 barely moves.
stability_results <- tibble()
for (drop_this in indicator_names) {
  keep_these <- setdiff(indicator_names, drop_this)
  sub_pca <- prcomp(monthly_stress_data[, keep_these], scale. = TRUE)
  sub_index <- sub_pca$x[, 1]
  if (cor(sub_index, monthly_stress_data[[keep_these[1]]]) < 0) {
    sub_index <- -sub_index
  }
  stability_results <- bind_rows(
    stability_results,
    tibble(
      dropped_indicator = drop_this,
      pc1_percent = round(100 * sub_pca$sdev[1]^2 / length(keep_these), 1),
      cor_with_full_index = round(cor(sub_index, stress_index), 3)
    )
  )
}
stability_results
# Correlation stays above 0.96 no matter which indicator is dropped: broad & stable!

# Plot the recovered stress signal over time.
stress_plot_data <- monthly_stress_data |>
  mutate(
    hidden_stress = as.numeric(scale(hidden_stress)),
    pca_index     = as.numeric(scale(stress_index)),
    simple_avg    = as.numeric(scale(equal_weight_index))
  ) |>
  select(month, hidden_stress, pca_index, simple_avg) |>
  pivot_longer(-month, names_to = "series", values_to = "value") |>
  mutate(series = factor(
    series,
    levels = c("hidden_stress", "pca_index", "simple_avg"),
    labels = c("Hidden true stress", "PCA index (PC1)", "Simple average")
  ))

ggplot(stress_plot_data, aes(month, value, colour = series)) +
  geom_line(linewidth = 0.85, alpha = 0.9) +
  labs(
    title = "PCA recovers a hidden monthly stress signal",
    subtitle = "Sign aligned to VIX so peaks truly represent high stress",
    x = NULL, y = "Standardised index", colour = NULL
  ) +
  theme(legend.position = "bottom")
