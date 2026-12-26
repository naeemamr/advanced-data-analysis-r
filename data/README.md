# Data folder

```text
data/
├── raw/          original files, never edited by hand (committed to Git)
├── processed/    cleaned files, rebuilt by scripts (NOT committed)
│   ├── workshop-01/
│   ├── workshop-02/
│   └── workshop-03/
└── metadata/     codebooks and data dictionaries (committed)
    ├── workshop-01/
    ├── workshop-02/
    └── workshop-03/
```

Each workshop gets its own subfolder inside `processed/` and `metadata/`.

**VI Rule:** nothing in `raw/` is ever changed. If something needs fixing, the fix is written as code in a cleaning script, so anyone can see and repeat it.

## Datasets

### `raw/global_development_intro.csv` (Workshop 1)

| Item | Value |
|---|---|
| Original file name | `Global_Development_Intro_1.csv` |
| Source | World Bank World Development Indicators (WDI) download, last updated 2026-07-13 |
| Rows | 399 = 19 countries × 21 years (2000–2020) |
| Columns | 16 |
| Unit of analysis | one country in one year (a **country-year**) |
| Structure | balanced panel: every country has all 21 years |
| SHA-256 | `fe028163abe1b0ded8e2e143574094779b93abf6eb18d9bce58f3dc832312829` |

Metadata:

- `metadata/workshop-01/global_development_codebook.pdf`: the official codebook (covers 9 of the 16 columns).
- `metadata/workshop-01/global_development_dictionary.csv`: a full dictionary of all 16 columns, with measurement scale and every cleaning decision.

### Known differences between the codebook and the CSV

1. The codebook calls the ISO code `country_code`; the CSV calls it `iso3c`. The cleaning script renames it to `country_code`.
2. Seven CSV columns are not in the codebook: `status`, `lastupdated`, `capital`, `longitude`, `latitude`, `income`, `lending`. They come from the World Bank API download. They are documented in the dictionary instead.
3. `status` is completely empty and is dropped.
4. `income` is today's World Bank income group, repeated for every year. It is **not** the group the country was in during year 2000.

### Important limitation (links to Lecture 1, "Sampling frame")

The 19 countries were **chosen**, not randomly sampled. Results describe these 19 countries only. They are not an estimate for "the world".

### `raw/hbat.csv` (Workshop 2)

| Item | Value |
|---|---|
| Original file name | `hbat.csv` |
| Source | Hair, Black, Babin & Anderson (2019), *Multivariate Data Analysis*, 8th ed., HBAT customer survey companion dataset |
| Rows | 100 business customers |
| Columns | 24 (`ID`, 5 profile variables, 13 perception ratings on 0–10 scales, 5 outcome/loyalty variables) |
| Unit of analysis | one B2B customer firm |
| Structure | cross-sectional survey (no missing values) |
| SHA-256 | `58d7f89474e2cc9857f7cad1e31f3a095e62fb39413486917e0651a9a425ea88` |

Metadata:

- `metadata/workshop-02/hbat_dictionary.csv`: full dictionary of all 24 columns, including original textbook codes (`X1`–`X23`), measurement scales, roles in Workshop 2, and cleaning/reverse-scoring decisions.

### Notes on `hbat.csv`

1. Column names are converted to `snake_case` by `workshops/workshop-02/01_prepare_hbat.R`; the raw file in `data/raw/` is never edited.
2. Categorical codes (`CustomerType`, `IndustryType`, `FirmSize`, `Region`, `DistributionSystem`, `StrategicAlliance`) are converted into labelled factors (`customer_type` is ordered: `<1 year` < `1-5 years` < `>5 years`).
3. HBAT is a fictional textbook dataset designed to behave like real B2B survey data. Treat findings as methodological practice rather than empirical facts about a real paper manufacturer.

### `raw/macro_stress_ts.csv` (Workshop 3)

| Item | Value |
|---|---|
| Original file name | `lecture4_ts.csv` |
| Source | BINF 901 simulated monthly macroeconomic stress and activity growth series |
| Rows | 240 monthly observations (`2006-01` to `2025-12`) |
| Columns | 3 (`month`, `stress`, `growth`) |
| Unit of analysis | one calendar month |
| Structure | regular monthly time series (no missing values) |
| SHA-256 | `bb6262ad2d9124319b8d3a23f8bcd8168efe7f2f7cf0c33b6ffdb2e8248d83af` |

Metadata:

- `metadata/workshop-03/macro_stress_ts_dictionary.csv`: full dictionary of `macro_stress_ts.csv` (raw + derived columns) plus the four built-in R time series used in Workshop 3.

### Built-in R series used in Workshop 3

| R object | Frequency & span | Observations | Role in Workshop 3 |
|---|---|---|---|
| `AirPassengers` | Monthly, 1949–1960 | 144 | Logs, classical/STL decomposition, seasonal adjustment, Airline ARIMA |
| `co2` | Monthly, 1959–1997 | 468 | Decomposition comparison & chronological holdout forecast |
| `nottem` | Monthly, 1920–1939 | 240 | Seasonal-only decomposition & stationarity contrast |
| `EuStockMarkets[, "DAX"]` | Daily trading days, 1991–1998 | 1,860 | Random walk / unit root, log returns, volatility clustering |
