# Workshop 2 glossary: jargon → plain words → our data

Each term: the scientific word, what it means in everyday language, and where you meet it in HBAT or the Capstone stress-index bridge.

## Multicollinearity & Regression

| Term | In plain words | In our data |
|---|---|---|
| **Multicollinearity** | Predictors overlap so closely that regression struggles to separate their effects. | `e_commerce` and `salesforce_image` correlate at r = 0.79. |
| **VIF (Variance Inflation Factor)** | How many times larger a coefficient's variance is due to overlap (`1 / (1 - R²_j)`). | `complaint_resolution` has VIF = 4.72 in the 10-rating OLS model. |
| **Sign flip** | A regression coefficient points the opposite way from its simple correlation because of overlap. | `e_commerce` correlates +0.28 with `satisfaction`, yet its OLS slope is -0.42. |

## Principal Component Analysis (PCA)

| Term | In plain words | In our data |
|---|---|---|
| **Principal component (PC)** | A new axis formed as a weighted sum of original variables to capture maximum remaining spread. | PC1 of `complaint_resolution` and `delivery_speed` captures 93.3% of their combined variance. |
| **Eigenvalue (λ)** | The variance carried by one component. For standardised data, eigenvalues sum to the number of variables. | On 13 standardised HBAT ratings, eigenvalues sum to 13 (PC1 = 3.57). |
| **Eigenvector (weight)** | The unit-length direction of a component (`pc$rotation`). Tells you how to combine standardised variables. | Both ratings get weight 0.707 in the 2D example. |
| **Loading** | The correlation between an original variable and a component (`eigenvector × √eigenvalue`). What you read to name it. | `complaint_resolution` loads 0.97 on the 2D PC1. |
| **Component score** | Each row's coordinate on a new component (`pc$x`). | Customer 4 scores low on the post-sale service PC1. |
| **Scree plot** | A line chart of eigenvalues from largest to smallest; look for the "elbow" where the slope flattens. | HBAT's scree plot flattens after 4–5 components. |
| **Kaiser rule** | Rule of thumb: keep components with eigenvalue > 1 (more variance than one single variable). | Keeps 5 PCs on 13 ratings — PC5 barely clears it at 1.005! |
| **Standardisation (`scale. = TRUE`)** | Rescaling every variable to mean 0 and SD 1 before PCA so units/spreads don't distort results. | Without it, `competitive_pricing` (SD 1.55) dominates `e_commerce` (SD 0.70). |
| **Sign indeterminacy** | PCA axes can point either `+` or `−` with identical variance explained. Always anchor the sign! | In `macro_sim`, raw PC1 loads negatively on all 5 stress indicators until flipped. |

## Factor Analysis & Reliability

| Term | In plain words | In our data |
|---|---|---|
| **Latent variable** | An underlying concept we cannot observe directly, only through related indicators. | "Postsale Service" shows through complaint handling, billing, and delivery speed. |
| **Communality (h²)** | The share of a variable's variance explained by the retained factors. | `delivery_speed` has h² = 0.89 in the 4-factor component solution. |
| **Uniqueness (u²)** | The share of a variable's variance NOT explained by the factors (`1 - h²`). | `advertising` keeps more unique variance under common factor analysis. |
| **Bartlett's test** | Checks whether the correlation matrix differs from an identity matrix (i.e., variables overlap at all). | χ² = 949, df = 78, p < 0.001 on 13 ratings. |
| **KMO / MSA** | Measures how much correlation is *shared* across the whole set (KMO) or per variable (MSA). Keep ≥ 0.50. | `new_products` (0.31) and `price_flexibility` (0.44) are dropped sequentially. |
| **Varimax rotation** | Turns axes at 90° so each variable loads cleanly on one factor without changing fit or communalities. | Reveals the 4 clear blocks on HBAT (total variance stays 79.6% on 11 items). |
| **Oblimin rotation** | An oblique rotation that lets factors correlate with one another. | Max correlation between HBAT factors is 0.30. |
| **Cross-loading** | One variable loads strongly on two factors (squared-loading ratio < 1.5). | `product_line` loads 0.59 on Service and 0.64 on Value (ratio = 1.18) → dropped. |
| **Summated scale** | Simple average of the items that belong to one factor. Easy to explain to managers. | Average of `complaint_resolution`, `order_billing`, `delivery_speed`. |
| **Cronbach's α** | Measures whether items in a scale move consistently together (≥ 0.70 is the usual bar). | Service 0.90, Marketing 0.78, Tech Support 0.80, Product Value 0.57 (2 items). |
| **Reverse-scoring** | Flipping a negatively loaded item (`max - x`) before averaging or computing α. | `10 - competitive_pricing` turns Product Value α from **−1.33** to **+0.57**. |

## Cluster Analysis

| Term | In plain words | In our data |
|---|---|---|
| **Euclidean distance** | Straight-line distance between two rows across all clustering variables. | Measures how alike two HBAT customers' ratings are. |
| **Surrogate variable** | One representative item per factor, preventing correlated groups from triple-counting. | 5 clustering variables instead of all 13 ratings. |
| **Ward's method** | Hierarchical clustering that merges the two groups causing the smallest jump in within-group spread. | Used to build the dendrogram and choose starting centres for k-means. |
| **k-means** | Partitions rows into `k` groups by assigning to the nearest centre and updating means repeatedly. | Reassigns 12 of 100 customers starting from Ward's centres. |
| **Local optimum (`nstart`)** | k-means can stop at a suboptimal grouping depending on its random start; `nstart = 50` tries 50 starts. | Demo shows `nstart = 1` bouncing across different WSS values. |
| **Elbow plot** | Plot of within-cluster sum of squares vs `k`; look for where extra clusters stop helping much. | Smooth bend on HBAT — no sharp cliff. |
| **Silhouette width** | How well each row fits its own cluster vs the nearest other cluster (−1 to +1; < 0.25 = weak). | Mean silhouette ≈ 0.20 on HBAT: a continuum, not crisp islands. |
| **External validation** | Checking clusters against variables *not* used to build them. | Segment 2 is 100% outside North America; `likely_to_recommend` differs (p = 0.044). |

## AI-Era Code Auditing & Verification

| Term | In plain words | In our data |
|---|---|---|
| **Silent bug** | Code that runs with zero errors yet produces scientifically wrong numbers. | All 6 bugs in `02_audit_buggy_pca.R`! |
| **Data leakage** | Accidentally feeding IDs or outcomes into an unsupervised method. | Passing `id` and `purchase_level` into `prcomp()`. |
| **`stopifnot()` guardrail** | An automated assertion that stops the script loudly if an assumption fails. | `stopifnot(cor(pc1, vix_z) > 0)` catches sign flips automatically. |
| **Leave-one-out stability** | Dropping each indicator in turn and checking whether the index stays consistent. | Capstone Phase 2 bridge check in Section 7. |
