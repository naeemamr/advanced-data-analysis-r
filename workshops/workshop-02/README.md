# Workshop 2: PCA, Factor Analysis & Clustering in R

**Course:** BINF 901 Advanced Data Analysis · **Lecture link:** Multivariate Structure (PCA, Factor Analysis & Clustering) · **Capstone link:** Phase 2 (building & checking a stress index)

## What you will be able to do afterwards

1. Spot overlapping predictors with a correlation heatmap and VIF — and see why overlap can flip regression signs.
2. Explain eigenvalues, weights, loadings, and scores in plain English.
3. Run scaled PCA with `prcomp(..., scale. = TRUE)` and understand why leaving out scaling distorts the result.
4. Check suitability with Bartlett's test and KMO/MSA, dropping lone-wolf items one at a time.
5. Rotate components with Varimax to get clear, nameable factors, and spot cross-loadings.
6. Reverse-score opposite-direction items, check Cronbach's alpha honestly, and re-run regression on clean factor scores.
7. Group customers with Ward's tree + `k-means`, read silhouette scores honestly, and check groups against held-out variables.
8. Build a sign-aligned monthly stress index and check its stability by dropping one indicator at a time.

## How to use this workshop

Before running a tricky block, pause and guess what will happen. Try changing one setting (like `scale. = FALSE` or skipping reverse-scoring) to see *why* each step matters, then apply the workflow on your own in `exercises.qmd`.

## Files in this folder

| File | What it is | Who uses it |
|---|---|---|
| `01_prepare_hbat.R` | Short pipeline step: raw HBAT CSV → clean data with checks | Everyone; sourced by other files |
| `workshop-02-walkthrough.R` | Main teaching script, written step by step with plain-English function notes | Live session |
| `exercises.qmd` | Guided practice, a short bug-spotting snippet, and an independent transfer task | Students |
| `solutions.qmd` | Worked answers | Students, after trying |
| `report.qmd` | Reproducible portfolio report template (Quarto) | Deliverable model |
| `glossary.md` | Every technical term → plain words → our data | Reference |

## Dataset

`data/raw/hbat.csv`: 100 B2B customer firms × 24 columns (13 perception ratings on 0–10 scales, 5 profile variables, 5 outcomes) from Hair et al. (2019). See `data/README.md` and `data/metadata/workshop-02/hbat_dictionary.csv`. Section 7 also simulates 120 monthly stress indicators (`set.seed(901)`) as a bridge to Capstone Phase 2.

## Before the session

1. Open `advanced-data-analysis-r.Rproj` in RStudio.
2. In the **Console**, install and load Workshop 2 packages:

```r
source("scripts/setup.R")
setup_workshop(2)
```

3. Build the clean HBAT dataset:

```r
source("workshops/workshop-02/01_prepare_hbat.R")
```

It should print `Clean HBAT data saved: 100 rows x 25 columns.`

## Teaching notes & common errors

- **`psych::alpha()` vs `ggplot2::alpha()`:** always write `psych::alpha()` explicitly when both packages are loaded.
- **Matrix column error in `car::vif()`:** turn factor scores into a tibble (`as_tibble(final_four_factors$scores)`) before calling `lm()`.
- **Weak findings are real findings:** Product Value's 2-item alpha is `0.57` (after reverse-scoring) and HBAT's mean silhouette is `0.20`. Report limits honestly.
- **Common errors:** `could not find function "KMO"` (run `library(psych)`); `object 'hbat' not found` (run Section 0); `'data/raw/hbat.csv' does not exist` (open the `.Rproj` file first).

## Portfolio deliverable

Copy `report.qmd`, change the author, add one extension from Part 5 of `exercises.qmd` (either the 2020 global development PCA index or the leave-one-indicator-out stability check), and render a reproducible HTML report.
