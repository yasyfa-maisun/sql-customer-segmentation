-- ============================================================
-- Project : Customer Segmentation (RFM) - UCI Online Retail II
-- File    : 06_cohort_retention.sql
-- Stage   : 6 - Cohort Retention Analysis
-- Author  : Yasyfa Maisun Majidah
-- Purpose : RFM is a snapshot at one point in time. Cohort analysis shows
--           behaviour OVER time: of the customers who bought for the first
--           time in a given month, what % came back in the following months?
-- Input   : onlineretail.transactions_final  (clean data, rules 1-7)
-- Output  : onlineretail.customer_cohort     (first purchase month per customer)
--           onlineretail.active_months       (months in which each customer bought)
--           onlineretail.cohort_activity     (cohort + month index per active month)
--           onlineretail.cohort_retention    (retention % per cohort and month, for the dashboard)
--
-- Key terms:
--   cohort       = month of a customer's FIRST purchase
--   month_index  = months since the first purchase (0 = first month)
--   retention %  = active customers in month n / cohort size (month 0) x 100
-- ============================================================


-- ------------------------------------------------------------
-- 6.1 First purchase month per customer (= cohort)
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.customer_cohort AS
SELECT
  customer_id,
  MIN(DATE_TRUNC(DATE(invoice_date), MONTH)) AS cohort_month
FROM onlineretail.transactions_final
GROUP BY customer_id;


-- ------------------------------------------------------------
-- 6.2 Active months per customer
-- DISTINCT: a customer who bought 3 times in the same month counts once
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.active_months AS
SELECT DISTINCT
  customer_id,
  DATE_TRUNC(DATE(invoice_date), MONTH) AS active_month
FROM onlineretail.transactions_final;


-- ------------------------------------------------------------
-- 6.3 Month index: how many months after the first purchase
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.cohort_activity AS
SELECT
  a.customer_id,
  c.cohort_month,
  a.active_month,
  DATE_DIFF(a.active_month, c.cohort_month, MONTH) AS month_index
FROM onlineretail.active_months AS a
JOIN onlineretail.customer_cohort AS c
  ON a.customer_id = c.customer_id;


-- ------------------------------------------------------------
-- 6.4 Retention % per cohort and month (long format)
-- The triangle / heatmap shape is built later in Looker Studio (pivot table)
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.cohort_retention AS
WITH active AS (
  SELECT
    cohort_month,
    month_index,
    COUNT(DISTINCT customer_id) AS active_customers
  FROM onlineretail.cohort_activity
  GROUP BY cohort_month, month_index
),
cohort_size AS (
  SELECT
    cohort_month,
    active_customers AS cohort_size
  FROM active
  WHERE month_index = 0
)
SELECT
  a.cohort_month,
  a.month_index,
  a.active_customers,
  s.cohort_size,
  ROUND(100 * a.active_customers / s.cohort_size, 2) AS retention_pct
FROM active AS a
JOIN cohort_size AS s
  ON a.cohort_month = s.cohort_month;


-- 6.4b Preview: first 4 months of the 2010 cohorts
-- (ORDER BY is placed here because a saved table has no fixed row order)
SELECT *
FROM onlineretail.cohort_retention
WHERE cohort_month BETWEEN DATE '2010-01-01' AND DATE '2010-12-01'
  AND month_index <= 3
ORDER BY cohort_month, month_index;

-- Result   :
--   Cohort   | Size | Month 1 | Month 2 | Month 3
--   Jan 2010 |  366 |  21.04% |  31.69% |  31.69%
--   Feb 2010 |  374 |  23.53% |  22.73% |  29.41%
--   Mar 2010 |  441 |  18.82% |  23.13% |  24.26%
--
--   Table sizes: active_months = 25,428 rows | cohort_activity = 25,428 rows
--                (same size -> every active month was matched to a cohort)
--                cohort_retention = 325 rows = 1 + 2 + ... + 25
--                (a full triangle: every cohort has at least 1 active customer
--                 in every month it can be observed)
--
-- Insight  : - Only ~19% - 24% of new customers buy again in the very next month.
--            - Retention does NOT simply fall month after month: it often goes UP
--              in months 2 - 3 (Jan 2010: 21% -> 32%). Customers return
--              irregularly, typical for wholesalers who restock every few months.
--            - The Dec 2009 cohort is much larger (951 customers vs ~300 - 450 in
--              other months) with month-1 retention of 34.81% -> it contains
--              existing customers, not only new ones (left-censoring, see 6.6).


-- ============================================================
-- 6.5 Validation
-- ============================================================

-- 6.5a Retention at month 0 must be 100% for every cohort
SELECT
  MIN(retention_pct) AS min_retention_month0,
  MAX(retention_pct) AS max_retention_month0
FROM onlineretail.cohort_retention
WHERE month_index = 0;

-- Expected : both = 100
-- Result   : min 100.0 | max 100.0
-- Check    : PASSED - every cohort starts at 100% in its first month

-- 6.5b Every customer belongs to exactly one cohort
SELECT
  SUM(cohort_size) AS total_cohort_size,
  COUNT(*)         AS total_cohorts
FROM onlineretail.cohort_retention
WHERE month_index = 0;

-- Expected : total_cohort_size = 5,839 | total_cohorts = 25 (Dec 2009 - Dec 2011)
-- Result   : 5,839 customers | 25 cohorts
-- Check    : PASSED - every customer belongs to exactly one cohort,
--            one cohort per month from Dec 2009 to Dec 2011


-- ------------------------------------------------------------
-- 6.6 Average retention at month 1, 3, 6 and 12
-- Censoring is handled explicitly:
--   - Dec 2009 cohort is excluded (LEFT-censoring): the data starts in Dec 2009,
--     so all existing customers look "new" in that month
--   - a cohort is only included for month n if month n is fully observed
--     (RIGHT-censoring): e.g. the Oct 2011 cohort cannot have a month-12 value
--   - Dec 2011 is excluded as an observation month because it only has 8 days,
--     which would make retention look lower than it really is
-- Months where a cohort had 0 active customers have no row in cohort_retention,
-- so COALESCE turns them into 0 instead of skipping them.
-- Two averages are shown:
--   avg_retention      = simple average of the cohorts' retention %
--   weighted_retention = total returning customers / total cohort size
--                        (larger cohorts count more)
-- ------------------------------------------------------------
WITH last_month AS (
  SELECT MAX(active_month) AS last_active_month       -- 2011-12-01 (partial month)
  FROM onlineretail.cohort_activity
),
cohorts AS (
  SELECT cohort_month, cohort_size
  FROM onlineretail.cohort_retention
  WHERE month_index = 0
),
month_n AS (
  SELECT n FROM UNNEST([1, 3, 6, 12]) AS n
)
SELECT
  m.n                                                                     AS month_index,
  COUNT(*)                                                                AS total_cohorts,
  ROUND(AVG(COALESCE(r.retention_pct, 0)), 2)                             AS avg_retention,
  ROUND(100 * SUM(COALESCE(r.active_customers, 0)) / SUM(c.cohort_size), 2) AS weighted_retention
FROM cohorts AS c
CROSS JOIN month_n AS m
CROSS JOIN last_month AS l
LEFT JOIN onlineretail.cohort_retention AS r
  ON  r.cohort_month = c.cohort_month
  AND r.month_index  = m.n
WHERE c.cohort_month > DATE '2009-12-01'                                     -- left-censoring
  AND DATE_ADD(c.cohort_month, INTERVAL m.n MONTH) < l.last_active_month     -- right-censoring + partial Dec 2011
GROUP BY m.n
ORDER BY m.n;

-- Result   :
--   Month | Cohorts included | Avg retention | Weighted retention
--   1     |               22 |        20.59% |             20.89%
--   3     |               20 |        20.99% |             21.08%
--   6     |               17 |        17.29% |             18.44%
--   12    |               11 |        17.95% |             18.44%
-- Check    : PASSED - number of cohorts matches the censoring rules:
--            24 cohorts (Jan 2010 - Dec 2011) minus those whose month n is not
--            fully observed: month 1 -> Jan 2010 - Oct 2011 (22),
--            month 3 -> up to Aug 2011 (20), month 6 -> up to May 2011 (17),
--            month 12 -> up to Nov 2010 (11)
--
-- Insight  : - About 1 in 5 new customers buys again in any given later month
--              (~21% in month 1 and month 3).
--            - The biggest loss happens right after the first purchase:
--              ~79% of new customers do not buy in the next month.
--            - After that, retention is remarkably STABLE: ~18% are still active
--              in month 6 and month 12. Customers who come back once tend to
--              become a lasting customer base.
--            - Simple and weighted averages are almost the same, so the result is
--              not driven by a few large cohorts.
--            -> The key moment is the second purchase: a follow-up offer in the
--               first weeks after the first order should have the biggest impact.


-- ------------------------------------------------------------
-- 6.7 Overall return rate
-- What % of customers came back in ANY later month after their first month?
-- (different from frequency >= 2 in 4.4a: a second order in the SAME month
--  counts as frequency 2 but not as a return in a later month)
-- ------------------------------------------------------------
SELECT
  COUNT(DISTINCT customer_id)                                           AS total_customers,
  COUNT(DISTINCT IF(month_index >= 1, customer_id, NULL))               AS returned_customers,
  ROUND(100 * COUNT(DISTINCT IF(month_index >= 1, customer_id, NULL))
            / COUNT(DISTINCT customer_id), 2)                           AS pct_returned
FROM onlineretail.cohort_activity;

-- Expected : total_customers = 5,839 | pct_returned a bit below 72.38%
--            (72.38% = customers with frequency >= 2, see 4.4a)
-- Result   : 5,839 customers | 4,086 returned in a later month | 69.98%
-- Check    : PASSED - slightly below 72.38% as expected
-- Note     : - Frequency >= 2 (4.4a) = 5,839 - 1,613 = 4,226 customers.
--              4,226 - 4,086 = 140 customers (2.4%) ordered more than once but
--              ONLY within their first month, and never came back afterwards.
--            - 1,753 customers (30.02%) never bought again after their first month.
--            - This is a lower bound: customers acquired in the last months of 2011
--              have had little time to return (right-censoring).
-- Insight  : In any single month only ~21% of a cohort is active (6.6), but over
--            the whole period 70% of customers came back at least once ->
--            customers return irregularly rather than every month.
