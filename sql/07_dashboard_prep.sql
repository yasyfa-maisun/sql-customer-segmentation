-- ============================================================
-- Project : Customer Segmentation (RFM) - UCI Online Retail II
-- File    : 07_dashboard_prep.sql
-- Stage   : 7 - Dashboard Preparation
-- Author  : Yasyfa Maisun Majidah
-- Purpose : Prepare the extra tables the Looker Studio dashboard needs
--           that were not saved in Stages 3-6:
--             - revenue by country (top-10 country chart, page 1)
--             - one main country per customer (country filter, page 2)
--             - a fixed segment order (same order in every chart)
--           Tables from Stages 3-6 are NOT changed.
-- Input   : onlineretail.transactions_final  (clean data, rules 1-7)
--           onlineretail.rfm_segments        (one row per customer + segment)
-- Output  : onlineretail.country_summary     (for the dashboard)
--           onlineretail.rfm_dashboard       (for the dashboard)
--
-- Dashboard tables exported to Google Sheets (Sandbox tables expire):
--   monthly_summary (03) | country_summary (07) | segment_summary (05)
--   rfm_dashboard (07)   | cohort_retention (06) | top_products_by_segment (05)
-- ============================================================


-- ------------------------------------------------------------
-- 7.1a Revenue by country
-- Same logic as 3.3 in 03_business_overview.sql, but saved as a table
-- because the dashboard needs it (3.3 was only displayed).
-- monthly_summary cannot be used here: it has no country column.
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.country_summary AS
SELECT
  country,
  ROUND(SUM(revenue), 2)                                     AS revenue,
  ROUND(SUM(revenue) / SUM(SUM(revenue)) OVER () * 100, 2)   AS pct_revenue,
  COUNT(DISTINCT invoice)                                    AS total_orders,
  COUNT(DISTINCT customer_id)                                AS total_customers
FROM onlineretail.transactions_final
GROUP BY country;


-- 7.1a-b Reading the table (largest revenue first)
-- (ORDER BY is placed here because a saved table has no fixed row order)
SELECT *
FROM onlineretail.country_summary
ORDER BY revenue DESC
LIMIT 10;

-- Expected : same top 10 as 3.3 (United Kingdom 83.52%, EIRE 3.46%,
--            Netherlands 3.32%, Germany 2.31%, France 1.79% ...)
-- Result   : top 10 countries
--   #  | Country        | Revenue        | % rev  | Orders | Customers
--   1  | United Kingdom | £13,753,958.14 | 83.52% | 33,136 |     5,326
--   2  | EIRE           |    £569,548.58 |  3.46% |    523 |         3
--   3  | Netherlands    |    £546,262.53 |  3.32% |    214 |        22
--   4  | Germany        |    £379,977.15 |  2.31% |    752 |       107
--   5  | France         |    £294,346.95 |  1.79% |    587 |        93
--   6  | Australia      |    £166,769.80 |  1.01% |     86 |        15
--   7  | Switzerland    |     £92,699.96 |  0.56% |     79 |        22
--   8  | Spain          |     £85,092.83 |  0.52% |    141 |        38
--   9  | Sweden         |     £84,249.74 |  0.51% |     97 |        19
--   10 | Denmark        |     £63,478.19 |  0.39% |     42 |        12
-- Check    : PASSED - revenue, % and customers match 3.3 exactly
-- Note     : BigQuery shows the UK revenue as 1.375395814E7 (scientific
--            notation); this is display only, the stored value is 13,753,958.14


-- ------------------------------------------------------------
-- 7.1b RFM segments + main country + segment order
-- main_country uses the same rule as 5.2 in 05_segment_profile.sql:
-- the country with the highest revenue for that customer
-- (ties broken alphabetically by country name), so every customer
-- has exactly ONE country and the country filter never double-counts.
-- segment_order keeps the 9 segments in the same order in every chart
-- (from most to least valuable / active), instead of alphabetical order.
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.rfm_dashboard AS
WITH main_country AS (
  SELECT
    customer_id,
    country
  FROM onlineretail.transactions_final
  GROUP BY customer_id, country
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY customer_id
    ORDER BY SUM(revenue) DESC, country
  ) = 1
)
SELECT
  s.*,
  m.country AS main_country,
  CASE s.segment
    WHEN 'Champions'           THEN 1
    WHEN 'Loyal Customers'     THEN 2
    WHEN 'Potential Loyalists' THEN 3
    WHEN 'New Customers'       THEN 4
    WHEN 'Promising'           THEN 5
    WHEN 'Need Attention'      THEN 6
    WHEN 'About to Sleep'      THEN 7
    WHEN 'At Risk'             THEN 8
    WHEN 'Hibernating/Lost'    THEN 9
  END AS segment_order                               -- NULL = unknown segment (must stay empty)
FROM onlineretail.rfm_segments AS s
JOIN main_country AS m
  ON s.customer_id = m.customer_id;


-- ============================================================
-- 7.1c Validation
-- Both tables must match the numbers validated in earlier stages
-- ============================================================
SELECT
  (SELECT COUNT(*) FROM onlineretail.country_summary)                     AS countries,
  (SELECT CAST(ROUND(SUM(revenue), 2) AS NUMERIC)
   FROM onlineretail.country_summary)                                     AS country_revenue,
  (SELECT COUNT(*) FROM onlineretail.rfm_dashboard)                       AS customers,
  (SELECT COUNT(DISTINCT customer_id) FROM onlineretail.rfm_dashboard)    AS unique_customers,
  (SELECT COUNTIF(main_country = 'United Kingdom')
   FROM onlineretail.rfm_dashboard)                                       AS uk_customers,
  (SELECT COUNTIF(segment_order IS NULL) FROM onlineretail.rfm_dashboard) AS missing_order;

-- Expected : countries = 41 | country_revenue = £16,467,059.60 (same as 3.1)
--            customers = unique_customers = 5,839 (one row per customer, same as 4.2b)
--            uk_customers = 5,326 (same as 5.2) | missing_order = 0
-- Result   : 41 countries | £16,467,059.60 | 5,839 rows | 5,839 unique customers
--            5,326 UK customers | 0 missing segment_order
-- Check    : PASSED - matches 3.1 (revenue), 4.2b (one row per customer)
--            and 5.2 (UK customers); every segment got an order number


-- 7.1d Segment check: the JOIN must not drop or duplicate any customer
SELECT
  segment_order,
  segment,
  COUNT(*)                     AS total_customers,
  ROUND(SUM(monetary), 2)      AS total_revenue
FROM onlineretail.rfm_dashboard
GROUP BY segment_order, segment
ORDER BY segment_order;

-- Expected : 9 rows, same customers and revenue per segment as 5.1b
--            (Champions 1,270 / £11,429,588.98 ... New Customers 72 / £24,591.78)
-- Result   :
--   # | Segment             | Customers | Revenue
--   1 | Champions           |     1,270 | £11,429,588.98
--   2 | Loyal Customers     |     1,177 |  £2,505,893.30
--   3 | Potential Loyalists |       327 |    £184,730.57
--   4 | New Customers       |        72 |     £24,591.78
--   5 | Promising           |       185 |     £42,426.55
--   6 | Need Attention      |       235 |    £142,505.09
--   7 | About to Sleep      |       237 |     £57,599.92
--   8 | At Risk             |       643 |  £1,481,621.68
--   9 | Hibernating/Lost    |     1,693 |    £598,101.73
-- Check    : PASSED - customers and revenue per segment match 5.1b exactly
--            -> the JOIN with main_country did not drop or duplicate anyone