# Workshop 2 glossary: jargon → plain words → our data

Each term in everyday words, with the exact place you see it in HBAT or the Capstone stress index.

## Why we simplify variables

| Term | In plain words | In our data |
|---|---|---|
| **Multicollinearity** | Two or more columns tell almost the same story, confusing the regression. | `e_commerce` and `salesforce_image` move together at `r = 0.79`. |
| **VIF (Variance Inflation Factor)** | A score for how badly overlap inflates a regression error bar. `1` = clean, `> 5` = warning. | `complaint_resolution` reaches `4.72` in the 10-rating model. |
| **Sign flip** | A predictor points one way alone, then flips the opposite way inside a crowded regression. | `e_commerce` correlates `+0.28` with satisfaction, yet its slope is `-0.42`. |

## Principal Component Analysis (PCA)

| Term | In plain words | In our data |
|---|---|---|
| **Principal component (PC)** | A single combined score built from overlapping columns to keep as much information as possible. | PC1 of `complaint_resolution` and `delivery_speed` keeps `93.3%` of their info. |
| **Eigenvalue** | How many original columns' worth of information one component carries. | On 13 standardised ratings, eigenvalues add up to `13` (PC1 = `3.57`). |
| **Weight (eigenvector)** | The recipe numbers telling R how much of each column goes into the component (`$rotation`). | Both ratings get weight `0.71` in the 2-rating example. |
| **Loading** | The simple correlation (`-1` to `+1`) between a column and a component. Read this to name it. | `complaint_resolution` loads `0.97` on the 2-rating PC1. |
| **Score** | Each row's single new number along a component (`$x`). | One score per customer (or one stress score per month). |
| **Scree plot** | A downhill chart of eigenvalues; look for the "elbow" where the drop flattens out. | HBAT drops sharply, then flattens after 4–5 components. |
| **Kaiser rule** | Keep components whose eigenvalue is above `1` (worth more than a single raw column). | Keeps 5 on 13 ratings — though PC5 barely clears it at `1.005`. |
| **Standardising (`scale. = TRUE`)** | Putting every column on the same footing (mean 0, SD 1) before PCA so wide spreads don't cheat. | Without it, `competitive_pricing` (SD `1.55`) crowds out `e_commerce` (SD `0.70`). |
| **Sign flip in PCA** | PCA doesn't care whether an axis points up or down; you choose the direction that makes sense. | Raw PC1 in `monthly_stress_data` points down until we align it with VIX. |

## Factor analysis & reliability

| Term | In plain words | In our data |
|---|---|---|
| **Latent variable** | A big idea you can't ask directly, only see through several related questions. | "Postsale Service" shows in complaints, billing, and delivery speed. |
| **Communality (h²)** | The share of a rating's information captured by the factors (`0` to `1`). | `delivery_speed` has `0.89` captured by the 4 factors. |
| **Bartlett's test** | A quick yes/no check: "Do the ratings correlate at all?" | Tiny p-value (`< 0.001`) confirms real overlap. |
| **KMO & MSA** | A `0` to `1` "teamwork score" for the whole table (KMO) or one rating (MSA). Drop items `< 0.50`. | `new_products` (`0.31`) and `price_flexibility` (`0.44`) are dropped one by one. |
| **Varimax rotation** | Turning the camera angle so each rating lines up cleanly with one group. Total fit doesn't change. | Gives our 4 clear, nameable HBAT factors (`80.6%` variance). |
| **Oblimin rotation** | Like Varimax, except groups are allowed to correlate slightly instead of staying at 90°. | Max correlation among HBAT factors is `0.30` (modest). |
| **Cross-loading** | A rating stuck halfway between two groups (ratio of squared loadings `< 1.5`). | `product_line` splits between Service (`0.59`) and Value (`0.64`) → dropped. |
| **Cronbach's alpha** | Checks whether items inside one group genuinely agree (`>= 0.70` is the usual bar). | Service `0.90`, Marketing `0.78`, Tech `0.80`, Value `0.57` (only 2 items). |
| **Reverse-scoring** | Flipping a negatively worded or opposite-direction item (`10 - rating`) before combining. | Turns Product Value alpha from **`-1.33`** to **`+0.57`**. |

## Clustering

| Term | In plain words | In our data |
|---|---|---|
| **Euclidean distance** | Straight-line gap between two rows across the chosen ratings. | Tells R which two HBAT customers look most alike. |
| **Representative (surrogate) rating** | Picking one rating per factor so correlated columns don't get triple-counted. | 5 ratings used instead of all 13. |
| **Ward's method** | Builds a family tree by merging the two closest groups with the smallest jump in spread. | Used to pick clean starting centres for `k-means`. |
| **k-means** | Sorts rows into `k` groups by assigning each row to its nearest group average and repeating. | Reassigns 12 of 100 customers after starting from Ward's groups. |
| **`nstart`** | How many random starting guesses `k-means` tries before keeping the best result. | `nstart = 50` avoids getting stuck in an unlucky grouping. |
| **Elbow plot** | Total within-group spread plotted against `k`; look for where extra groups stop helping much. | Smooth bend on HBAT — no sharp cliff. |
| **Silhouette score** | How neatly each row sits in its own group vs the nearest neighbour (`-1` to `+1`; `< 0.25` = blurry). | Mean `0.20` on HBAT: gradual overlap, not sharp islands. |
| **External validation** | Checking whether groups differ on columns *not* used to build them. | Segment 2 is 100% outside North America; recommend differs (`p = 0.044`). |
