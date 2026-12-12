# Customer Segmentation (RFM) & Retention Analysis — UCI Online Retail II

**SQL analysis in Google BigQuery of 1M+ transactions from a UK online gift retailer, answering three questions a marketing manager would ask: who are our most valuable customers, who is slipping away, and where should a limited promotion budget go?**

![BigQuery](https://img.shields.io/badge/Google%20BigQuery-SQL-4285F4?logo=googlebigquery&logoColor=white)
![Looker Studio](https://img.shields.io/badge/Looker%20Studio-Dashboard-4285F4?logo=looker&logoColor=white)
![Google Colab](https://img.shields.io/badge/Google%20Colab-Python-F9AB00?logo=googlecolab&logoColor=white)

📊 **[Open the interactive dashboard (Looker Studio)](https://datastudio.google.com/reporting/d3f16807-2696-4c38-b9e3-822bac00b790)**

![Dashboard – Customer Segments](images/dashboard_02_segments.png)

---

## Key findings

| # | Finding | Evidence |
|---|---|---|
| 1 | **Revenue depends on a small group of customers.** | The top 20% of customers generate **76.66%** of revenue. The *Champions* segment is 21.75% of customers but **69.41%** of revenue (£11.43M). |
| 2 | **£1.48M of past revenue is slipping away.** | **643 *At Risk* customers** used to spend more on average (£2,304) than *Loyal Customers* (£2,129), but have not bought for ~360 days. Just **20 of them account for £403K** (27% of the segment). |
| 3 | **The second purchase is the critical moment.** | ~**79%** of new customers do not buy again the next month, but retention then stays stable at **~18%** in months 6 and 12. 70% of customers come back at least once. |
| 4 | **The business runs on the pre-Christmas season.** | All top-5 months fall in **Sep–Nov**; November (~£1.12M) is ~2.3× February. Revenue was flat year-on-year (Jan–Nov 2011 −0.9% vs 2010). |
| 5 | **Two "hero products" lead almost every segment.** | *REGENCY CAKESTAND 3 TIER* and *WHITE HANGING HEART T-LIGHT HOLDER* top the list for Champions, Loyal **and** At Risk customers — a natural anchor for win-back offers. |
| 6 | **Raw data overstated revenue.** | The 4 largest "sales" (incl. one £168,469.60 line) were later cancelled. Matching cancellations one-to-one removed **£601.5K (3.52%)** of revenue that never happened. |

## Recommendations

Prioritised by recoverable value. Campaigns should launch **before September**, ahead of the Sep–Nov peak.

| Priority | Segment | Situation | Action | Channel | Success KPI |
|---|---|---|---|---|---|
| 1 | **At Risk** | 643 customers, £1.48M past revenue, ~360 days inactive | Win-back offer built around their favourite products; personal contact for the top 20 (£403K) | Account manager call (top 20), personalised email (rest) | % returning within 60 days; revenue recovered |
| 2 | **Champions** | 1,270 customers → 69.41% of revenue | Loyalty programme, early access to the Christmas range, volume discounts | Email, account manager | Retention; revenue share held at ≥69% |
| 3 | **Loyal Customers** | 1,177 customers → 15.22% of revenue | Cross-sell hero products, tiered rewards to move them up to Champions | Email | % moving to Champions; orders per customer |
| 4 | **New Customers + Promising** | 257 customers, 1–1.2 orders, recent | Second-purchase offer in the first weeks after the first order | Automated email flow | Repeat-purchase rate within 30–60 days |
| 5 | **Potential Loyalists + Need Attention** | 562 customers, ~2.3 orders | Personalised recommendations, time-limited bundles | Email | Orders per customer; % moving to Loyal |
| 6 | **About to Sleep** | 237 customers, ~107 days inactive | Low-cost reminder before they go quiet | Automated email | Reactivation rate |
| 7 | **Hibernating/Lost** | 1,693 customers (29%) → 3.63% of revenue | Cheap mass campaign only; keep spend minimal | Mass email | Cost per returning customer |

---

## Dashboard

Three pages, built in Looker Studio from summary tables exported to Google Sheets.

| Page | Question it answers | Preview |
|---|---|---|
| 1. Business Overview | How big is the business, when does it sell, and where? | ![Overview](images/dashboard_01_overview.png) |
| 2. Customer Segments | Which segments drive revenue, and who should we contact first? | ![Segments](images/dashboard_02_segments.png) |
| 3. Retention | Do new customers come back? | ![Retention](images/dashboard_03_retention.png) |

🔗 [Open the live dashboard](https://datastudio.google.com/reporting/d3f16807-2696-4c38-b9e3-822bac00b790)

---

## Dataset

| | |
|---|---|
| **Source** | [Online Retail II — UCI Machine Learning Repository](https://archive.ics.uci.edu/dataset/502/online+retail+ii) (Chen, 2012), licence CC BY 4.0 |
| **Business** | UK-based online retailer of giftware; many customers are wholesalers |
| **Period** | 1 Dec 2009 – 9 Dec 2011 |
| **Size** | 1,067,371 rows (1 row = 1 product line in 1 invoice), 8 columns |
| **Columns** | `invoice`, `stock_code`, `description`, `quantity`, `invoice_date`, `price`, `customer_id`, `country` |

The raw data is not included in this repository. See [`data/README.md`](data/README.md) for how to download it.

## Tools & techniques

- **Google BigQuery (SQL)** — all cleaning, analysis and summary tables
- **Google Colab (Python, pandas)** — converting the Excel file to CSV for upload
- **Looker Studio + Google Sheets** — dashboard

SQL used: CTEs, window functions (`NTILE`, `ROW_NUMBER`, `SUM() OVER`), `QUALIFY`, `CASE`, correlated `EXISTS` subqueries, `DATE_TRUNC` / `DATE_DIFF`, `APPROX_QUANTILES`, `UNNEST`, `COALESCE`, `SAFE_DIVIDE`, `REGEXP_CONTAINS`.

Every query in the `.sql` files is followed by comment blocks — **Expected → Result → Check → Insight / Decision** — so each number can be traced and re-validated.

---

## Process

| Stage | File | What it does | Output tables |
|---|---|---|---|
| 0 | [`notebook/00_data_preparation.ipynb`](notebook/00_data_preparation.ipynb) | Convert Excel (2 sheets) to CSV and upload to BigQuery | `transactions` |
| 1 | [`sql/01_exploration.sql`](sql/01_exploration.sql) | Data-quality check: missing IDs, cancellations, non-product codes, duplicates | – |
| 2 | [`sql/02_cleaning.sql`](sql/02_cleaning.sql) | 7 cleaning rules, validation, cancelled-order matching | `transactions_clean`, `transactions_final` |
| 3 | [`sql/03_business_overview.sql`](sql/03_business_overview.sql) | KPIs, monthly trend, countries, Pareto check | `monthly_summary` |
| 4 | [`sql/04_rfm.sql`](sql/04_rfm.sql) | R, F, M values → scores 1–5 → 9 segments | `summary_rfm`, `rfm_scores`, `rfm_scores_fm`, `rfm_segments` |
| 5 | [`sql/05_segment_profile.sql`](sql/05_segment_profile.sql) | Segment value, country mix, top products, At Risk priority list | `segment_summary`, `top_products_by_segment` |
| 6 | [`sql/06_cohort_retention.sql`](sql/06_cohort_retention.sql) | Monthly cohorts, retention %, censoring | `customer_cohort`, `active_months`, `cohort_activity`, `cohort_retention` |
| 7 | [`sql/07_dashboard_prep.sql`](sql/07_dashboard_prep.sql) | Extra tables for the dashboard (country summary, segment order) | `country_summary`, `rfm_dashboard` |

### 1. Cleaning: 1,067,371 → 770,398 rows

Rules are applied cumulatively, so each removed row is counted once.

| Step | Rule | Rows left | Removed |
|---|---|---:|---:|
| 0 | Raw data | 1,067,371 | – |
| 1 | `customer_id` not empty (RFM is per customer) | 824,364 | 243,007 |
| 2 | Not a cancellation invoice (`C…`) | 805,620 | 18,744 |
| 3 | `quantity > 0` | 805,620 | 0 |
| 4 | `price > 0` | 805,549 | 71 |
| 5 | Product codes only (no postage, fees, manual adjustments) | 802,632 | 2,917 |
| 6 | Exact duplicates removed | 776,577 | 26,055 |
| 7 | Purchases that were later cancelled | **770,398** | 6,179 |

**Final table:** 770,398 rows · 36,329 orders · 5,839 customers · £16,467,059.60 revenue.

**Why rule 7?** Removing cancellation rows does not remove the *original* purchase. The largest line in the data (£168,469.60) was cancelled right after it was placed, but would still have counted as revenue and inflated that customer's Monetary score. Two matching methods were compared:

| Method | Rows flagged | Revenue flagged |
|---|---:|---:|
| Loose: any earlier purchase with the same customer, product and quantity | 9,228 | £731,340.30 |
| **One-to-one: each cancellation matched to the most recent such purchase only** | **6,179** | **£601,508.37** |

The loose rule over-flagged 3,049 genuine repeat purchases, so the one-to-one rule (`ROW_NUMBER() … QUALIFY = 1`) was used.

### 2. RFM scoring

- **Snapshot date:** 2011-12-10 (day after the last transaction), so recency is measured as if the analysis were done then.
- **Recency & Monetary:** `NTILE(5)`, with `customer_id` as a tie-breaker so scores are identical on every run.
- **Frequency:** fixed bins instead of `NTILE`, because **27.62%** of customers ordered exactly once — `NTILE` would have split identical customers into scores 1 and 2.

  | F score | 1 | 2 | 3 | 4 | 5 |
  |---|---|---|---|---|---|
  | Orders | 1 | 2 | 3–4 | 5–9 | ≥ 10 |

- **FM score** = (F + M) / 2, because frequency and monetary move together.
- **Segments** (first matching rule wins):

  | Segment | Rule | Customers | % customers | % revenue |
  |---|---|---:|---:|---:|
  | New Customers | R = 5, F = 1 | 72 | 1.23% | 0.15% |
  | Champions | R ≥ 4, FM ≥ 4 | 1,270 | 21.75% | 69.41% |
  | Loyal Customers | R ≥ 3, FM ≥ 3 | 1,177 | 20.16% | 15.22% |
  | Potential Loyalists | R ≥ 4, FM ≥ 2 | 327 | 5.60% | 1.12% |
  | Promising | R ≥ 4 (rest) | 185 | 3.17% | 0.26% |
  | Need Attention | R = 3, FM ≥ 2 | 235 | 4.02% | 0.87% |
  | About to Sleep | R = 3 (rest) | 237 | 4.06% | 0.35% |
  | At Risk | R ≤ 2, FM ≥ 3 | 643 | 11.01% | 9.00% |
  | Hibernating/Lost | R ≤ 2 (rest) | 1,693 | 28.99% | 3.63% |

### 3. Cohort retention

Customers are grouped by the month of their first purchase (25 cohorts). Retention in month *n* = share of the cohort that bought in that month.

| Month after first purchase | 1 | 3 | 6 | 12 |
|---|---:|---:|---:|---:|
| Weighted retention | 20.89% | 21.08% | 18.44% | 18.44% |
| Cohorts included | 22 | 20 | 17 | 11 |

Censoring is handled explicitly:
- **Left-censoring:** the Dec 2009 cohort (951 customers, 34.81% month-1 retention) contains existing customers who only *look* new because the data starts that month → excluded from averages.
- **Right-censoring:** a cohort is only counted for month *n* if that month is fully observed; Dec 2011 (8 days of data) is excluded as an observation month.

---

## Limitations

- **22.77% of rows have no `customer_id`** and are excluded. All revenue figures describe *identified* customers only.
- **Revenue, not profit:** the data has no cost or margin, so "value" means sales value.
- **Historical snapshot:** the analysis is as of 10 Dec 2011; segments describe that moment, not today.
- **Wholesalers and retail buyers are mixed.** A few accounts are very large (e.g. 3 customers in Ireland ≈ £570K), which affects Monetary scores and averages.
- **Segment thresholds are rule-based judgment calls**, not optimised; different cut-offs would move customers between neighbouring segments.
- **Cancellation matching is a heuristic** (same customer, product and quantity, most recent earlier purchase); partial cancellations are not matched.
- **Late cohorts have had little time to return**, so the 70% "ever returned" rate is a lower bound.
- **Recommendations are untested.** Their impact has not been measured.

## Next steps

- **A/B test the win-back campaign** for At Risk customers (treatment vs control) before rolling it out.
- Separate wholesale and retail customers (e.g. by order size) and segment them separately.
- Compare the rule-based segments with a clustering approach (e.g. k-means on R, F, M).
- Estimate customer lifetime value to size the budget for each segment.

---

## How to reproduce

1. Download `online_retail_II.xlsx` from the [UCI repository](https://archive.ics.uci.edu/dataset/502/online+retail+ii).
2. Run [`notebook/00_data_preparation.ipynb`](notebook/00_data_preparation.ipynb) in Google Colab to create `retail_part1.csv` and `retail_part2.csv`.
3. In BigQuery, create a dataset named `onlineretail`, then upload both CSVs into one table named `transactions` (second file with *Write preference: Append to table*, schema auto-detect). Check that `invoice_date` is `TIMESTAMP`.
4. Run the SQL files **in order** (`01` → `07`). Run one query at a time (highlight it, then *Run*), because later queries read the tables created by earlier ones.
5. Compare your results with the `Result` comments under each query. Key control numbers: 770,398 rows · 5,839 customers · £16,467,059.60.

> Using a different dataset name? Replace every `onlineretail.` prefix in the SQL files.

## Repository structure

```
sql-customer-segmentation/
├── README.md
├── sql/
│   ├── 01_exploration.sql
│   ├── 02_cleaning.sql
│   ├── 03_business_overview.sql
│   ├── 04_rfm.sql
│   ├── 05_segment_profile.sql
│   ├── 06_cohort_retention.sql
│   └── 07_dashboard_prep.sql
├── notebook/
│   └── 00_data_preparation.ipynb
├── data/
│   └── README.md
└── images/
    ├── dashboard_01_overview.png
    ├── dashboard_02_segments.png
    └── dashboard_03_retention.png
```

---

## Author

**Yasyfa Maisun Majidah** — Data Analyst · B.Sc. Mathematics

[Portfolio](https://yasyfa-maisun.github.io) · [LinkedIn](https://www.linkedin.com/in/yasyfa-maisun) · [Email](mailto:yasyfa.maisun01@gmail.com)

*Dataset: Chen, D. (2012). Online Retail II [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D — licensed under CC BY 4.0.*
