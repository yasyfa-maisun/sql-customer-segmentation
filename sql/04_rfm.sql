-- ============================================================
-- Project : Customer Segmentation (RFM) - UCI Online Retail II
-- File    : 04_rfm.sql
-- Stage   : 4 - RFM Calculation
-- Author  : Yasyfa Maisun Majidah
-- Purpose : Summarise every customer into one row with
--             R (Recency)   : days since the last purchase
--             F (Frequency) : number of orders (distinct invoices)
--             M (Monetary)  : total spending
--           and turn each value into a score from 1 (worst) to 5 (best)
-- Input   : onlineretail.transactions_final  (clean data, rules 1-7)
-- Output  : onlineretail.summary_rfm         (R, F, M values per customer)
--           onlineretail.rfm_scores          (R, F, M scores per customer)
-- ============================================================


-- ------------------------------------------------------------
-- 4.1 Snapshot date and recency preview
-- The data ends in 2011, so recency is measured from the day AFTER
-- the last transaction (as if the analysis was done on that day),
-- not from today's date.
-- ------------------------------------------------------------
WITH snapshot AS (
  SELECT
    DATE_ADD(MAX(DATE(invoice_date)), INTERVAL 1 DAY) AS snapshot_date
  FROM onlineretail.transactions_final
),
recency AS (
  SELECT
    customer_id,
    DATE_DIFF(
      (SELECT snapshot_date FROM snapshot),
      MAX(DATE(invoice_date)),
      DAY
    ) AS recency_days
  FROM onlineretail.transactions_final
  GROUP BY customer_id
)
SELECT *
FROM recency
ORDER BY recency_days;

-- Expected : snapshot date = 2011-12-10 (last transaction 2011-12-09 + 1 day)
--            smallest recency_days = 1
-- Result   : smallest recency_days = 1 (e.g. customers 13113, 13426, 15910, 12748 ...)
-- Check    : PASSED - customers who bought on the last day (2011-12-09)
--            have recency = 1, so the snapshot date is 2011-12-10


-- ------------------------------------------------------------
-- 4.2 RFM summary per customer
-- Frequency = COUNT(DISTINCT invoice), NOT COUNT(*):
-- one invoice has many product rows, COUNT(*) would count products, not orders
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.summary_rfm AS (
  WITH snapshot AS (
    SELECT
      DATE_ADD(MAX(DATE(invoice_date)), INTERVAL 1 DAY) AS snapshot_date
    FROM onlineretail.transactions_final
  )
  SELECT
    customer_id,
    MAX(invoice_date)              AS last_purchase_date,
    DATE_DIFF(
      (SELECT snapshot_date FROM snapshot),
      MAX(DATE(invoice_date)),
      DAY
    )                              AS recency,
    COUNT(DISTINCT invoice)        AS frequency,
    ROUND(SUM(revenue), 2)         AS monetary
  FROM onlineretail.transactions_final
  GROUP BY customer_id
);


-- 4.2b Validating the RFM summary
SELECT
  (SELECT COUNT(*) FROM onlineretail.summary_rfm)                    AS total_rows,
  (SELECT COUNT(DISTINCT customer_id)
   FROM onlineretail.transactions_final)                             AS unique_customers,
  (SELECT MIN(recency)   FROM onlineretail.summary_rfm)              AS min_recency,
  (SELECT MIN(frequency) FROM onlineretail.summary_rfm)              AS min_frequency,
  (SELECT MIN(monetary)  FROM onlineretail.summary_rfm)              AS min_monetary,
  (SELECT CAST(ROUND(SUM(monetary), 2) AS NUMERIC)
   FROM onlineretail.summary_rfm)                                    AS total_monetary;

-- Expected : total_rows = unique_customers = 5,839 (one row per customer)
--            min_recency >= 1 | min_frequency >= 1 | min_monetary > 0
--            total_monetary ≈ £16,467,059.60 (small difference only from rounding per customer)
-- Result   : 5,839 rows | 5,839 unique customers | min recency 1 | min frequency 1
--            min monetary £2.90 | total monetary £16,467,059.60
-- Check    : PASSED - exactly one row per customer, and total monetary equals
--            total revenue in 03_business_overview.sql (3.1) exactly
-- Note     : the oldest customers have recency 739 days (last and only purchase
--            on 2009-12-01, the first day of the data)


-- ------------------------------------------------------------
-- 4.3 Distribution of R, F and M
-- Transaction data is usually right-skewed: most customers buy a little,
-- a few buy a lot. Comparing mean vs median shows how skewed it is.
-- ------------------------------------------------------------
SELECT
  'recency'                                   AS metric,
  MIN(recency)                                AS minimum,
  APPROX_QUANTILES(recency, 4)[OFFSET(1)]     AS q1,
  APPROX_QUANTILES(recency, 4)[OFFSET(2)]     AS median,
  APPROX_QUANTILES(recency, 4)[OFFSET(3)]     AS q3,
  MAX(recency)                                AS maximum,
  ROUND(AVG(recency), 2)                      AS mean
FROM onlineretail.summary_rfm
UNION ALL
SELECT
  'frequency',
  MIN(frequency),
  APPROX_QUANTILES(frequency, 4)[OFFSET(1)],
  APPROX_QUANTILES(frequency, 4)[OFFSET(2)],
  APPROX_QUANTILES(frequency, 4)[OFFSET(3)],
  MAX(frequency),
  ROUND(AVG(frequency), 2)
FROM onlineretail.summary_rfm
UNION ALL
SELECT
  'monetary',
  MIN(monetary),
  APPROX_QUANTILES(monetary, 4)[OFFSET(1)],
  APPROX_QUANTILES(monetary, 4)[OFFSET(2)],
  APPROX_QUANTILES(monetary, 4)[OFFSET(3)],
  MAX(monetary),
  ROUND(AVG(monetary), 2)
FROM onlineretail.summary_rfm;

-- Result   :
--   Metric    | Min   | Q1      | Median  | Q3        | Max         | Mean
--   recency   |  1    |  26     |  96     |   377     |        739  |   200.91
--   frequency |  1    |   1     |   3     |     7     |        369  |     6.22
--   monetary  | £2.90 | £332.17 | £840.08 | £2,207.52 | £579,128.64 | £2,820.18
--
-- Insight  : - All three metrics are right-skewed (mean > median):
--              monetary mean is 3.4x the median, frequency mean is 2x the median.
--            - Recency: half of the customers bought in the last 96 days,
--              but 25% have not bought for more than a year (> 377 days).
--            - Frequency: Q1 = 1 -> at least 25% of customers ordered only once
--              (confirms the tie problem checked in 4.4a).
--            - Monetary: the top customer spent £579,128.64, ~690x the median
--              customer and ~3.5% of total revenue on their own.
-- Decision : scores are based on RANKS (NTILE) or bins, not raw values,
--            so extreme customers such as large wholesalers do not distort
--            the scores of everyone else -> no need to remove outliers
-- Note     : values are shown with decimals (1.0, 26.0) because UNION ALL
--            converts all rows to the same type (FLOAT64, from monetary)


-- ============================================================
-- 4.4 Choosing the scoring method (1-5)
-- NTILE(5) splits customers into 5 equal groups by RANK, not by VALUE.
-- If many customers share the same value, NTILE puts identical customers
-- into different scores. So each metric is checked for ties first.
-- ============================================================

-- 4.4a Frequency: how many customers share the same frequency?
SELECT
  frequency,
  COUNT(*)                                                         AS total_customers,
  ROUND(COUNT(*) / SUM(COUNT(*)) OVER () * 100, 2)                 AS pct_customers,
  ROUND(SUM(COUNT(*)) OVER (ORDER BY frequency)
        / SUM(COUNT(*)) OVER () * 100, 2)                          AS cumulative_pct
FROM onlineretail.summary_rfm
GROUP BY frequency
ORDER BY frequency
LIMIT 10;

-- Result   :
--   Frequency | Customers | % customers | Cumulative %
--   1         |     1,613 |      27.62% |       27.62%
--   2         |       951 |      16.29% |       43.91%
--   3         |       665 |      11.39% |       55.30%
--   4         |       478 |       8.19% |       63.49%
--   5         |       356 |       6.10% |       69.58%
--   6         |       284 |       4.86% |       74.45%
--   7         |       213 |       3.65% |       78.10%
--   8         |       168 |       2.88% |       80.97%
--   9         |       155 |       2.65% |       83.63%
--   10        |       103 |       1.76% |       85.39%
--
--   Resulting score groups (fixed bins):
--   Score | Frequency | Customers | % customers
--   1     | 1         |     1,613 |      27.62%
--   2     | 2         |       951 |      16.29%
--   3     | 3-4       |     1,143 |      19.58%
--   4     | 5-9       |     1,176 |      20.14%
--   5     | >= 10     |       956 |      16.37%
--
-- Decision : more than 20% of customers have frequency = 1, so NTILE(5) would split
--            these identical customers into score 1 AND score 2.
--            -> Frequency uses FIXED bins instead:
--               f = 1     -> score 1
--               f = 2     -> score 2
--               f = 3-4   -> score 3
--               f = 5-9   -> score 4
--               f >= 10   -> score 5
--            The bins were chosen from the cumulative % so that every score
--            holds roughly 16% - 28% of customers (close to the 20% of NTILE),
--            while customers with the same frequency always get the same score.

-- 4.4b Recency & Monetary: share of the most common single value
SELECT
  'recency'                                     AS metric,
  ROUND(100 * MAX(total) / SUM(total), 2)       AS pct_most_common_value
FROM (
  SELECT recency, COUNT(*) AS total
  FROM onlineretail.summary_rfm
  GROUP BY recency
)
UNION ALL
SELECT
  'monetary',
  ROUND(100 * MAX(total) / SUM(total), 2)
FROM (
  SELECT monetary, COUNT(*) AS total
  FROM onlineretail.summary_rfm
  GROUP BY monetary
);

-- Result   : recency 1.76% | monetary 0.07%
--            (the most common recency value is shared by 1.76% of customers,
--             about 103 customers; the most common monetary value by only ~4)
-- Check    : PASSED - same as the previous run on transactions_clean
-- Decision : no single value holds a large share of customers -> ties are
--            negligible -> Recency and Monetary can use NTILE(5)

-- ------------------------------------------------------------
-- 4.5 RFM scores per customer
--   R : NTILE ordered by recency DESC  -> most recent buyers (small recency) get 5
--   F : fixed bins (see 4.4a)
--   M : NTILE ordered by monetary ASC  -> biggest spenders get 5
-- customer_id is added as a tie-breaker so the result is the same every run
-- (without it, customers with equal values may swap scores between runs)
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.rfm_scores AS
SELECT
  customer_id,
  recency,
  frequency,
  monetary,
  NTILE(5) OVER (ORDER BY recency DESC, customer_id)  AS r_score,
  CASE
    WHEN frequency = 1               THEN 1
    WHEN frequency = 2               THEN 2
    WHEN frequency BETWEEN 3 AND 4   THEN 3
    WHEN frequency BETWEEN 5 AND 9   THEN 4
    ELSE 5                                            -- frequency >= 10
  END                                                 AS f_score,
  NTILE(5) OVER (ORDER BY monetary ASC, customer_id)  AS m_score
FROM onlineretail.summary_rfm;


-- 4.5b Validating the scores
-- Each score should have the right direction:
--   higher r_score -> LOWER average recency (bought more recently)
--   higher f_score -> HIGHER average frequency
--   higher m_score -> HIGHER average monetary
SELECT 'R' AS score_type, r_score AS score, COUNT(*) AS total_customers,
       ROUND(AVG(recency), 1) AS avg_recency, ROUND(AVG(frequency), 1) AS avg_frequency,
       ROUND(AVG(monetary), 2) AS avg_monetary
FROM onlineretail.rfm_scores GROUP BY r_score
UNION ALL
SELECT 'F', f_score, COUNT(*),
       ROUND(AVG(recency), 1), ROUND(AVG(frequency), 1), ROUND(AVG(monetary), 2)
FROM onlineretail.rfm_scores GROUP BY f_score
UNION ALL
SELECT 'M', m_score, COUNT(*),
       ROUND(AVG(recency), 1), ROUND(AVG(frequency), 1), ROUND(AVG(monetary), 2)
FROM onlineretail.rfm_scores GROUP BY m_score
ORDER BY score_type, score;

-- Result   :
--   Type | Score | Customers | Avg recency | Avg frequency | Avg monetary
--   F    | 1     |     1,613 |       353.0 |           1.0 |      £343.01
--   F    | 2     |       951 |       242.9 |           2.0 |      £701.61
--   F    | 3     |     1,143 |       175.4 |           3.4 |    £1,105.47
--   F    | 4     |     1,176 |       107.9 |           6.6 |    £2,400.54
--   F    | 5     |       956 |        47.5 |          22.2 |   £11,673.61
--   M    | 1     |     1,168 |       347.2 |           1.3 |      £160.19
--   M    | 2     |     1,168 |       275.7 |           1.9 |      £414.85
--   M    | 3     |     1,168 |       188.0 |           3.4 |      £865.69
--   M    | 4     |     1,168 |       128.5 |           6.1 |    £1,851.77
--   M    | 5     |     1,167 |        65.0 |          18.4 |   £10,815.26
--   R    | 1     |     1,168 |       542.8 |           1.9 |      £670.01
--   R    | 2     |     1,168 |       308.5 |           3.2 |    £1,110.58
--   R    | 3     |     1,168 |       107.2 |           4.9 |    £1,843.91
--   R    | 4     |     1,168 |        36.3 |           6.9 |    £2,899.53
--   R    | 5     |     1,167 |         9.4 |          14.2 |    £7,580.98
-- Check    : PASSED
--            - F group sizes match the bins in 4.4a (1,613 / 951 / 1,143 / 1,176 / 956)
--            - R and M: 1,168 customers per score (1,167 in the last group,
--              because 5,839 is not divisible by 5)
--            - every score_type adds up to 5,839 customers
--            - directions are correct: higher r_score -> lower avg recency
--              (542.8 -> 9.4 days), higher f_score -> higher avg frequency
--              (1.0 -> 22.2), higher m_score -> higher avg monetary (£160 -> £10,815)
-- Insight  : R, F and M move together: customers who buy more often and spend
--            more also bought more recently. R5 customers (avg 9.4 days ago)
--            spend ~11x more than R1 customers (avg 542.8 days ago).
--            Loyal customers keep coming back; one-time buyers rarely return.


-- ============================================================
-- 4.6 Customer segments
-- Two axes are used:
--   R  = is the customer still active?
--   FM = how valuable is the customer? (average of f_score and m_score,
--        because F and M move together, see 4.5b)
-- ============================================================

-- 4.6a FM score
CREATE OR REPLACE TABLE onlineretail.rfm_scores_fm AS
SELECT
  customer_id,
  recency,
  frequency,
  monetary,
  r_score,
  f_score,
  m_score,
  ROUND((f_score + m_score) / 2, 2) AS fm_score    -- 1.0, 1.5, 2.0 ... 5.0
FROM onlineretail.rfm_scores;


-- 4.6b Segment labels
-- CASE is read from top to bottom and the FIRST matching rule wins,
-- so the most specific rule (New Customers) comes first.
-- "rest" rules only catch customers not taken by the rules above them.
--
--   #  Segment               Rule                    Meaning
--   1  New Customers         R = 5 and F = 1         first purchase, very recent
--   2  Champions             R >= 4 and FM >= 4      recent, frequent, big spenders
--   3  Loyal Customers       R >= 3 and FM >= 3      valuable and still active
--   4  Potential Loyalists   R >= 4 and FM >= 2      active, medium value
--   5  Promising             R >= 4 (rest)           active, low value so far
--   6  Need Attention        R = 3 and FM >= 2       slowing down, medium value
--   7  About to Sleep        R = 3 (rest)            slowing down, low value
--   8  At Risk               R <= 2 and FM >= 3      used to be valuable, now gone quiet
--   9  Hibernating/Lost      R <= 2 (rest)           inactive and low value
CREATE OR REPLACE TABLE onlineretail.rfm_segments AS
SELECT
  customer_id,
  recency,
  frequency,
  monetary,
  r_score,
  f_score,
  m_score,
  fm_score,
  CASE
    WHEN r_score = 5  AND f_score = 1     THEN 'New Customers'
    WHEN r_score >= 4 AND fm_score >= 4   THEN 'Champions'
    WHEN r_score >= 3 AND fm_score >= 3   THEN 'Loyal Customers'
    WHEN r_score >= 4 AND fm_score >= 2   THEN 'Potential Loyalists'
    WHEN r_score >= 4                     THEN 'Promising'
    WHEN r_score = 3  AND fm_score >= 2   THEN 'Need Attention'
    WHEN r_score = 3                      THEN 'About to Sleep'
    WHEN r_score <= 2 AND fm_score >= 3   THEN 'At Risk'
    WHEN r_score <= 2                     THEN 'Hibernating/Lost'
    ELSE 'Others'                                    -- safety net: must stay empty
  END AS segment
FROM onlineretail.rfm_scores_fm;


-- 4.6c Validating the segments
-- Every customer must get exactly one segment, and each segment's
-- averages must make sense (e.g. Champions: low recency, high monetary)
SELECT
  segment,
  COUNT(*)                                                 AS total_customers,
  ROUND(COUNT(*) / SUM(COUNT(*)) OVER () * 100, 2)         AS pct_customers,
  ROUND(AVG(recency), 1)                                   AS avg_recency,
  ROUND(AVG(frequency), 1)                                 AS avg_frequency,
  ROUND(AVG(monetary), 2)                                  AS avg_monetary
FROM onlineretail.rfm_segments
GROUP BY segment
ORDER BY total_customers DESC;

-- Expected : total customers of all segments = 5,839
--            no row with segment = 'Others'
--            Champions -> low avg recency, high avg frequency & monetary
--            At Risk   -> high avg recency, but fairly high frequency & monetary
-- Result   :
--   Segment             | Customers | % cust | Avg recency | Avg freq | Avg monetary
--   Hibernating/Lost    |     1,693 | 28.99% |       450.6 |      1.4 |      £353.28
--   Champions           |     1,270 | 21.75% |        19.9 |     17.0 |    £8,999.68
--   Loyal Customers     |     1,177 | 20.16% |        72.5 |      5.8 |    £2,129.05
--   At Risk             |       643 | 11.01% |       360.1 |      5.6 |    £2,304.23
--   Potential Loyalists |       327 |  5.60% |        27.5 |      2.3 |      £564.93
--   About to Sleep      |       237 |  4.06% |       107.4 |      1.1 |      £243.04
--   Need Attention      |       235 |  4.02% |       112.1 |      2.3 |      £606.40
--   Promising           |       185 |  3.17% |        34.9 |      1.2 |      £229.33
--   New Customers       |        72 |  1.23% |        11.5 |      1.0 |      £341.55
-- Check    : PASSED - 9 segments, 5,839 customers in total, no 'Others' row;
--            averages match the meaning of each segment
--            (Champions: 19.9 days / 17 orders / £9.0K; Hibernating: 450.6 days / 1.4 orders)
-- Insight  : - Champions are 21.75% of customers; by customers x avg monetary they
--              account for roughly £11.4M (~69% of revenue) -> exact share in Stage 5.1
--            - At Risk (643 customers) spent on average £2,304 - even MORE than
--              Loyal Customers (£2,129) - but have not bought for ~1 year (360 days)
--              -> roughly £1.5M of past revenue is slipping away: top win-back priority
--            - Hibernating/Lost is the largest group (29% of customers) but brings
--              only ~4% of revenue -> low-cost campaigns only
--            - Only 72 New Customers (1.23%) in the most recent R5 window