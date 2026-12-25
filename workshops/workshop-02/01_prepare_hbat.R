# =============================================================================
# Workshop 2 - Pipeline step 1: prepare the HBAT survey data
#
# What this script does, in one sentence:
#   It reads the untouched raw HBAT file, renames columns to snake_case,
#   labels categorical variables, adds a reverse-scored pricing column,
#   checks every assumption with stopifnot(), and saves clean copies.
#
# Input : data/raw/hbat.csv                               (never modified)
# Output: data/processed/workshop-02/hbat_clean.csv       (rebuilt every run)
#         data/processed/workshop-02/hbat_clean.rds       (keeps factor order)
#
# Run it: open the project (.Rproj), then in the Console type
#   source("workshops/workshop-02/01_prepare_hbat.R")
# =============================================================================

# ---- 1. Packages ------------------------------------------------------------
library(tidyverse)
library(here)

# ---- 2. Import --------------------------------------------------------------
raw <- read_csv(
  here("data", "raw", "hbat.csv"),
  show_col_types = FALSE
)

# ---- 3. Transform -----------------------------------------------------------
clean <- raw |>
  rename(
    id                   = ID,
    customer_type        = CustomerType,
    industry_type        = IndustryType,
    firm_size            = FirmSize,
    region               = Region,
    distribution_system  = DistributionSystem,
    product_quality      = ProductQuality,
    e_commerce           = ECommerce,
    technical_support    = TechnicalSupport,
    complaint_resolution = ComplaintResolution,
    advertising          = Advertising,
    product_line         = ProductLine,
    salesforce_image     = SalesforceImage,
    competitive_pricing  = CompetitivePricing,
    warranty_claims      = WarrantyClaims,
    new_products         = NewProducts,
    order_billing        = OrderBilling,
    price_flexibility    = PriceFlexibility,
    delivery_speed       = DeliverySpeed,
    satisfaction         = Satisfaction,
    likely_to_recommend  = LikelyToRecommend,
    likely_to_purchase   = LikelyToPurchase,
    purchase_level       = PurchaseLevel,
    strategic_alliance   = StrategicAlliance
  ) |>
  mutate(
    # Ordinal profile variable: relationship length has a natural order.
    customer_type = factor(
      customer_type,
      levels  = c(1, 2, 3),
      labels  = c("<1 year", "1-5 years", ">5 years"),
      ordered = TRUE
    ),
    # Nominal profile and alliance variables: labels instead of opaque 0/1.
    industry_type = factor(
      industry_type,
      levels = c(0, 1),
      labels = c("Magazine", "Newsprint")
    ),
    firm_size = factor(
      firm_size,
      levels = c(0, 1),
      labels = c("Small (<500)", "Large (500+)")
    ),
    region = factor(
      region,
      levels = c(0, 1),
      labels = c("USA/North America", "Outside North America")
    ),
    distribution_system = factor(
      distribution_system,
      levels = c(0, 1),
      labels = c("Indirect through broker", "Direct to customer")
    ),
    strategic_alliance = factor(
      strategic_alliance,
      levels = c(0, 1),
      labels = c("No", "Yes")
    ),
    # Reverse-scored copy of competitive_pricing for the Product Value scale.
    # Raw competitive_pricing stays untouched for PCA and factor analysis.
    competitive_pricing_rev = 10 - competitive_pricing
  )

rating_cols <- c(
  "product_quality", "e_commerce", "technical_support",
  "complaint_resolution", "advertising", "product_line",
  "salesforce_image", "competitive_pricing", "warranty_claims",
  "new_products", "order_billing", "price_flexibility", "delivery_speed"
)

# ---- 4. Check ---------------------------------------------------------------
# stopifnot() fails loudly if any expectation about the raw data is broken.
all_ratings_in_range <- clean |>
  select(all_of(rating_cols)) |>
  summarise(across(everything(), \(x) all(between(x, 0, 10)))) |>
  unlist() |>
  all()

stopifnot(
  "expected 100 customer rows"       = nrow(clean) == 100,
  "expected 25 columns after prep"   = ncol(clean) == 25,
  "one unique row per customer id"   = !any(duplicated(clean$id)),
  "no missing values in HBAT"        = sum(is.na(clean)) == 0,
  "all 13 ratings are on 0-10 scale" = all_ratings_in_range,
  "purchase_level is a percentage"   = all(between(clean$purchase_level, 0, 100)),
  "customer_type order preserved"    = is.ordered(clean$customer_type),
  "reverse score stays in 0-10"      = all(between(clean$competitive_pricing_rev, 0, 10))
)

# ---- 5. Save ----------------------------------------------------------------
out_dir <- here("data", "processed", "workshop-02")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

write_csv(clean, file.path(out_dir, "hbat_clean.csv"))
saveRDS(clean,   file.path(out_dir, "hbat_clean.rds"))

message("Clean HBAT data saved: ", nrow(clean), " rows x ", ncol(clean), " columns.")
