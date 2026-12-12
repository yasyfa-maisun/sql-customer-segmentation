# Data

The raw data is **not stored in this repository** (the Excel file is ~44 MB and is publicly available from the source).

**Download:** [Online Retail II — UCI Machine Learning Repository](https://archive.ics.uci.edu/dataset/502/online+retail+ii)
File: `online_retail_II.xlsx` (two sheets: *Year 2009-2010* and *Year 2010-2011*)

**Licence:** CC BY 4.0 — Chen, D. (2012). Online Retail II [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D

## Columns (after renaming in the notebook)

| Column | Type in BigQuery | Description |
|---|---|---|
| `invoice` | STRING | 6-digit invoice number; starts with `C` if it is a cancellation |
| `stock_code` | STRING | Product code; real products start with 5 digits |
| `description` | STRING | Product name |
| `quantity` | INTEGER | Units per line (negative for cancellations / adjustments) |
| `invoice_date` | TIMESTAMP | Date and time of the invoice |
| `price` | FLOAT | Unit price in GBP (£) |
| `customer_id` | INTEGER | 5-digit customer number (missing for 22.77% of rows) |
| `country` | STRING | Customer's country |

## BigQuery tables created by this project (dataset `onlineretail`)

| Table | Created in | Rows | Used by dashboard |
|---|---|---:|:---:|
| `transactions` | notebook (upload) | 1,067,371 | |
| `transactions_clean` | 02 | 776,577 | |
| `transactions_final` | 02 | 770,398 | |
| `monthly_summary` | 03 | 25 | ✓ |
| `summary_rfm`, `rfm_scores`, `rfm_scores_fm`, `rfm_segments` | 04 | 5,839 each | |
| `segment_summary` | 05 | 9 | ✓ |
| `top_products_by_segment` | 05 | 45 | ✓ |
| `customer_cohort` | 06 | 5,839 | |
| `active_months`, `cohort_activity` | 06 | 25,428 each | |
| `cohort_retention` | 06 | 325 | ✓ |
| `country_summary` | 07 | 41 | ✓ |
| `rfm_dashboard` | 07 | 5,839 | ✓ |
