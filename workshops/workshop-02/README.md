# Workshop 2: PCA, Factor Analysis & Clustering in R

**Course:** BINF 901 Advanced Data Analysis · **Lecture link:** Multivariate Structure (PCA, Factor Analysis & Clustering) · **Capstone link:** Phase 2 (building & checking a stress index)

## What you will be able to do afterwards

1. Diagnose multicollinearity with correlation heatmaps and VIF, and spot coefficient sign flips.
2. Explain eigenvalues, eigenvectors (weights), loadings, and scores in plain words — and never confuse weights with loadings.
3. Run scaled PCA with `prcomp(..., scale. = TRUE)` and show why leaving out scaling or leaking ID/outcome columns breaks the output.
4. Assess factor suitability with Bartlett's test and KMO/MSA, removing weak items sequentially and resolving cross-loadings.
5. Compare Varimax vs Oblimin rotation and component analysis vs common factor analysis (`psych::principal` vs `psych::fa`).
6. Reverse-score negatively loaded items, evaluate Cronbach's α honestly, and replace collinear predictors with orthogonal factor scores.
7. Run the hybrid Ward → k-means clustering workflow, read elbow and silhouette diagnostics honestly, and validate segments on held-out variables.
8. **Audit AI-generated multivariate R scripts** for silent bugs — including the PC1 sign-flip trap in monthly stress indices — and write `stopifnot()` guardrails to catch them.

## How this workshop teaches code

Generating R code with AI takes seconds; knowing whether the output is *trustworthy* is the real skill. Every file follows a research-backed learning loop:

- **PRIMM** (`[PREDICT]` → `[RUN & INVESTIGATE]` → `[MODIFY / SABOTAGE]` → `[MAKE]`): guess before running, inspect what actually happened, break a parameter on purpose, then transfer to a new dataset.
- **Use–Modify–Create**: move from working code → controlled changes → independent analysis (`exercises.qmd`).
- **Parsons Problems & Erroneous Examples**: reorder shuffled workflow steps and audit `02_audit_buggy_pca.R` (6 silent bugs that throw zero R errors!).
- **AI-Era Verification**: treat code as a claim to test with `stopifnot()` checks, sanity plots, and leave-one-out stability runs.

## Files in this folder

| File | What it is | Who uses it |
|---|---|---|
| `01_prepare_hbat.R` | Short pipeline step: `data/raw/hbat.csv` → clean data + `stopifnot()` checks | Everyone; sourced by other files |
| `workshop-02-walkthrough.R` | Main interactive teaching script with `[PREDICT]`, `[SABOTAGE]`, and `[AI AUDIT]` checkpoints | Live session |
| `02_audit_buggy_pca.R` | Runnable AI-generated script with **6 silent bugs** and zero R errors | Pair debugging exercise |
| `02_audit_buggy_pca_solutions.R` | Fixed version of the audit script with automated `stopifnot()` guardrails | After attempting the audit |
| `exercises.qmd` | Use–Modify–Debug/Reorder–Create exercises (includes Parsons problem & transfer task) | Students |
| `solutions.qmd` | Worked code and written answers | Students, after trying |
| `report.qmd` | Reproducible portfolio report template (Quarto) | Deliverable model |
| `glossary.md` | Jargon → plain words → HBAT & Capstone examples | Reference |

## Dataset

`data/raw/hbat.csv`: 100 B2B customer firms × 24 columns (13 perception ratings on 0–10 scales, 5 profile variables, 5 outcomes) from Hair et al. (2019). See `data/README.md` and `data/metadata/workshop-02/hbat_dictionary.csv`.

Section 7 also simulates 120 monthly observations of 5 standardised macro-stress indicators (`set.seed(901)`) to bridge directly into Capstone Phase 2.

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

If step 2 or 3 fails, bring the exact error message to the session.

## Teaching notes & common errors

- **`psych::alpha()` masks `ggplot2::alpha()`:** always write `psych::alpha(...)` explicitly whenever both `tidyverse` and `psych` are loaded.
- **Passing `p4$scores` directly to `lm()`:** convert factor scores to a tibble with named columns first, otherwise `car::vif()` fails on matrix-column terms.
- **Weak findings are real findings:** Product Value's two-item α is 0.571 (even after reverse-scoring) and HBAT's mean silhouette is ≈ 0.20. Reporting those limits honestly is part of good data analysis.
- **Common errors:** `could not find function "KMO"` (run `library(psych)`); `object 'hbat' not found` (run Section 0 from the top); `'data/raw/hbat.csv' does not exist` (project not opened via `.Rproj`).

## Portfolio deliverable

Copy `report.qmd`, add your name, include one extension from `exercises.qmd` Part 5 (either the 2020 global development PCA index or the leave-one-indicator-out stress-index stability check), and render a reproducible HTML report.
