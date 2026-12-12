-- ============================================================
-- Project : Customer Segmentation (RFM) - UCI Online Retail II
-- File    : 03_business_overview.sql
-- Stage   : 3 - Business Overview
-- Author  : Yasyfa Maisun Majidah
-- Purpose : Understand the overall state of the business
--           (size, trend, markets, customer concentration)
--           before segmenting customers with RFM
-- Input   : onlineretail.transactions_final  (clean data, rules 1-7)
-- Output  : onlineretail.monthly_summary     (for the dashboard)
-- ============================================================


-- ------------------------------------------------------------
-- 3.1 Key performance indicators (KPI)
-- How big is the business over the whole period?
-- AOV (average order value) = revenue / number of invoices,
-- because one invoice contains many product rows
-- ------------------------------------------------------------
SELECT
  CAST(ROUND(SUM(revenue), 2) AS NUMERIC)                         AS total_revenue,
  COUNT(DISTINCT invoice)                                         AS total_orders,
  COUNT(DISTINCT customer_id)                                     AS total_customers,
  ROUND(SAFE_DIVIDE(SUM(revenue), COUNT(DISTINCT invoice)), 2)    AS avg_order_value
FROM onlineretail.transactions_final;

-- Expected : total_revenue = £16,467,059.60 | total_orders = 36,329
--            total_customers = 5,839 (same as 2.5.2 in 02_cleaning.sql)
-- Result   : £16,467,059.60 revenue | 36,329 orders | 5,839 customers | AOV £453.28
-- Check    : PASSED - matches the final table validated in 02_cleaning.sql (2.5.2)
-- Note     : on average, one customer placed ~6.2 orders (36,329 / 5,839)
--            and spent ~£2,820 (16,467,059.60 / 5,839) over two years.
--            An AOV of £453 is high for a gift shop -> consistent with
--            many customers being wholesalers buying in bulk.


-- ------------------------------------------------------------
-- 3.2 Monthly trend
-- Is the business growing? Is there a seasonal pattern?
-- Saved as a table because it is used directly in the dashboard.
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.monthly_summary AS
WITH monthly AS (
  SELECT
    DATE_TRUNC(DATE(invoice_date), MONTH)                         AS month,
    COUNT(DISTINCT DATE(invoice_date))                            AS days_with_data,
    ROUND(SUM(revenue), 2)                                        AS revenue,
    COUNT(DISTINCT invoice)                                       AS total_orders,
    COUNT(DISTINCT customer_id)                                   AS active_customers,
    ROUND(SAFE_DIVIDE(SUM(revenue), COUNT(DISTINCT invoice)), 2)  AS avg_order_value
  FROM onlineretail.transactions_final
  GROUP BY month
)
SELECT
  *,
  month = (SELECT MAX(month) FROM monthly) AS is_partial_month   -- TRUE for the last month (Dec 2011, data stops on the 9th)
FROM monthly;




-- 3.2b Monthly trend in chronological order (to read the trend)
SELECT *
FROM onlineretail.monthly_summary
ORDER BY month;

-- Expected : 25 months (Dec 2009 - Dec 2011), Dec 2011 flagged as partial
-- Result   : 25 months | only Dec 2011 has is_partial_month = TRUE (8 days with data)
-- Check    : PASSED - sum of monthly revenue = £16,467,059.60 (same as 3.1)
--
--   Year | Revenue        | Note
--   2009 |    £670,757.46 | December only
--   2010 |  £8,039,320.18 | full year
--   2011 |  £7,756,981.96 | Jan - Dec 9 (Jan - Nov: £7,414,111.20)
--
-- Insight  :
--   1. Strong seasonality: revenue climbs every Sep -> Nov (Christmas season).
--      November is the peak in both years (£1.12M), about 2.3x February.
--      Sep - Nov 2010 = 36% of the full-year 2010 revenue.
--   2. December drops (Dec 2010: £556K, only 20 trading days) -> customers,
--      many of them wholesalers, stock up for Christmas BEFORE December.
--   3. Dec 2011 looks small (£343K) only because it has 8 days of data:
--      its daily average (~£42.9K/day) is almost the same as Nov 2011 (~£43.2K/day).
--   4. Flat year-on-year: Jan - Nov 2011 is 0.9% below Jan - Nov 2010.
--      Jan - Apr 2011 was weaker (-14.7%), but May - Nov 2011 recovered (+5.0%).
--   5. Active customers follow the same seasonal pattern:
--      lowest Jan 2010 (697), highest Nov 2011 (1,657).
--   6. The shop does not trade every day (20-27 trading days per month).


-- 3.2c Best months by revenue
SELECT
  month,
  revenue,
  total_orders,
  active_customers
FROM onlineretail.monthly_summary
WHERE NOT is_partial_month          -- a 9-day month cannot be compared fairly
ORDER BY revenue DESC
LIMIT 5;

-- Result   :
--   # | Month    | Revenue       | Orders | Active customers
--   1 | Nov 2010 | £1,124,729.19 |  2,552 | 1,601
--   2 | Nov 2011 | £1,123,570.20 |  2,631 | 1,657
--   3 | Oct 2010 |   £983,564.48 |  2,087 | 1,486
--   4 | Oct 2011 |   £971,910.86 |  1,885 | 1,356
--   5 | Sep 2011 |   £928,074.24 |  1,728 | 1,254
-- Check    : PASSED - consistent with 3.2b
-- Insight  : all top 5 months fall in Sep - Nov -> the pre-Christmas period
--            drives the business; marketing campaigns should start before September


-- ------------------------------------------------------------
-- 3.3 Revenue by country
-- Which markets matter most?
-- SUM(SUM(revenue)) OVER () = total revenue of all countries,
-- used as the denominator of the percentage
-- ------------------------------------------------------------
SELECT
  country,
  ROUND(SUM(revenue), 2)                                          AS revenue,
  ROUND(SUM(revenue) / SUM(SUM(revenue)) OVER () * 100, 2)        AS pct_revenue,
  COUNT(DISTINCT customer_id)                                     AS total_customers,
  ROUND(SAFE_DIVIDE(SUM(revenue), COUNT(DISTINCT customer_id)), 2) AS revenue_per_customer
FROM onlineretail.transactions_final
GROUP BY country
ORDER BY revenue DESC;

-- Result   : top 12 countries
--   #  | Country        | Revenue        | % rev  | Customers | Revenue / customer
--   1  | United Kingdom | £13,753,958.14 | 83.52% |     5,326 |      £2,582.42
--   2  | EIRE (Ireland) |    £569,548.58 |  3.46% |         3 |    £189,849.53
--   3  | Netherlands    |    £546,262.53 |  3.32% |        22 |     £24,830.12
--   4  | Germany        |    £379,977.15 |  2.31% |       107 |      £3,551.19
--   5  | France         |    £294,346.95 |  1.79% |        93 |      £3,165.02
--   6  | Australia      |    £166,769.80 |  1.01% |        15 |     £11,117.99
--   7  | Switzerland    |     £92,699.96 |  0.56% |        22 |      £4,213.63
--   8  | Spain          |     £85,092.83 |  0.52% |        38 |      £2,239.29
--   9  | Sweden         |     £84,249.74 |  0.51% |        19 |      £4,434.20
--   10 | Denmark        |     £63,478.19 |  0.39% |        12 |      £5,289.85
--   11 | Belgium        |     £56,803.77 |  0.34% |        29 |      £1,958.75
--   12 | Portugal       |     £46,134.48 |  0.28% |        22 |      £2,097.02
--   13-41 | 29 other countries |  £327,737.48 |  1.99% |
--   Total: 41 countries | £16,467,059.60 | 100%
--
-- Insight  :
--   1. The UK dominates: 83.52% of revenue and 5,326 of 5,839 customers (91%).
--      The business is essentially a domestic UK business.
--   2. EIRE: only 3 customers generate 3.46% of revenue (~£190K each, 74x the UK
--      average) -> almost certainly large wholesale / distributor accounts.
--   3. Netherlands (22 customers, ~£24.8K each) and Australia (15, ~£11.1K)
--      also look wholesale-driven: few customers, very high spend per customer.
--   4. Germany and France have many customers with spend close to the UK
--      average (~£3.2K - £3.6K) -> a broader, more "regular" customer base.
-- Note     : - These few very large accounts (e.g. EIRE) will almost certainly
--              get the highest Monetary score in Stage 4.
--            - A customer can appear under more than one country, so the sum of
--              total_customers can be slightly higher than 5,839.


-- ------------------------------------------------------------
-- 3.4 Customer concentration (Pareto check)
-- How much revenue comes from the top 20% of customers?
-- Customers are ranked by total spending and split into
-- 5 equal groups with NTILE(5): group 1 = top 20%
-- ------------------------------------------------------------
WITH customer_revenue AS (
  SELECT
    customer_id,
    SUM(revenue) AS revenue          -- no rounding here: round only in the final output
  FROM onlineretail.transactions_final
  GROUP BY customer_id
),
customer_group AS (
  SELECT
    customer_id,
    revenue,
    NTILE(5) OVER (ORDER BY revenue DESC) AS revenue_group
  FROM customer_revenue
)
SELECT
  revenue_group,
  COUNT(*)                                                        AS total_customers,
  ROUND(SUM(revenue), 2)                                          AS revenue,
  ROUND(SUM(revenue) / SUM(SUM(revenue)) OVER () * 100, 2)        AS pct_revenue,
  ROUND(SUM(SUM(revenue)) OVER (ORDER BY revenue_group)
        / SUM(SUM(revenue)) OVER () * 100, 2)                     AS cumulative_pct_revenue
FROM customer_group
GROUP BY revenue_group
ORDER BY revenue_group ASC;

-- Expected : 5 groups of ~1,168 customers each (5,839 / 5)
--            cumulative_pct_revenue of group 5 = 100
-- Result   :
--   Group        | Customers | Revenue        | % rev  | Cumulative % | Avg / customer
--   1 (top 20%)  |     1,168 | £12,624,268.04 | 76.66% |  76.66%      |    £10,808.45
--   2            |     1,168 |  £2,161,199.32 | 13.12% |  89.79%      |     £1,850.34
--   3            |     1,168 |  £1,010,532.39 |  6.14% |  95.92%      |       £865.18
--   4            |     1,168 |    £484,234.16 |  2.94% |  98.87%      |       £414.58
--   5 (bottom)   |     1,167 |    £186,825.69 |  1.13% | 100.00%      |       £160.09
-- Check    : PASSED - 5,839 customers in total, group revenues add up to
--            £16,467,059.60, cumulative % of group 5 = 100
--
-- Insight  : - The top 20% of customers generate 76.66% of revenue
--              (very close to the classic 80/20 Pareto rule).
--            - The top 40% generate almost 90% of revenue.
--            - The bottom 60% of customers together bring only 10.21%.
--            - An average top-20% customer spends ~£10.8K, about 67x more
--              than an average bottom-20% customer (~£160).
--            -> Revenue depends heavily on a small group of customers.
--               Losing them would hurt the business far more than losing
--               many small customers, so customers should be segmented and
--               treated differently -> this is the reason for RFM (Stage 4).