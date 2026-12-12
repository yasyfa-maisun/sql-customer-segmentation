-- ============================================================
-- Project : Customer Segmentation (RFM) - UCI Online Retail II
-- File    : 02_cleaning.sql
-- Stage   : 2 - Data Cleaning
-- Author  : Yasyfa Maisun Majidah
-- Purpose : Remove rows that would distort the RFM calculation
--           and build a clean table for all next stages
-- Input   : onlineretail.transactions        (raw data, never modified)
-- Output  : onlineretail.transactions_clean  (rules 1-6, clean data + revenue column)
--           onlineretail.transactions_final  (rules 1-7, used in all next stages)
--
-- Cleaning rules (based on findings in 01_exploration.sql):
--   1. customer_id is not empty      -> RFM is calculated per customer
--   2. invoice does not start with C -> cancellations are not purchases
--   3. quantity > 0                  -> remove stock adjustments
--   4. price > 0                     -> remove free items & accounting adjustments
--   5. stock_code starts with 5 digits -> keep products only (no postage / fees)
--   6. remove exact duplicate rows   -> avoid double counting
--   7. remove purchases that were later cancelled (found in 2.4, applied in 2.5)
--                                    -> cancelled orders are not real revenue
-- ============================================================


-- ------------------------------------------------------------
-- 2.1 Cleaning log
-- How many rows remain after each rule is applied?
-- Rules are applied CUMULATIVELY (each step keeps all previous rules),
-- so every removed row is counted only once, at the first rule it fails.
-- Note: the order of rules changes the number removed per step,
--       but not the final number of rows.
-- ------------------------------------------------------------
SELECT
  COUNT(*) AS step0_raw_rows,

  COUNTIF(customer_id IS NOT NULL) AS step1_has_customer_id,

  COUNTIF(customer_id IS NOT NULL
          AND NOT STARTS_WITH(invoice, 'C')) AS step2_not_cancelled,

  COUNTIF(customer_id IS NOT NULL
          AND NOT STARTS_WITH(invoice, 'C')
          AND quantity > 0) AS step3_positive_qty,

  COUNTIF(customer_id IS NOT NULL
          AND NOT STARTS_WITH(invoice, 'C')
          AND quantity > 0
          AND price > 0) AS step4_positive_price,

  COUNTIF(customer_id IS NOT NULL
          AND NOT STARTS_WITH(invoice, 'C')
          AND quantity > 0
          AND price > 0
          AND REGEXP_CONTAINS(stock_code, r'^[0-9]{5}')) AS step5_valid_product,

  -- step 6 cannot use COUNTIF (it removes duplicates, not rows that fail a condition),
  -- so it counts unique rows among the rows that passed rules 1-5
  (SELECT COUNT(DISTINCT TO_JSON_STRING(t))
   FROM onlineretail.transactions AS t
   WHERE customer_id IS NOT NULL
     AND NOT STARTS_WITH(invoice, 'C')
     AND quantity > 0
     AND price > 0
     AND REGEXP_CONTAINS(stock_code, r'^[0-9]{5}')) AS step6_no_duplicates

FROM onlineretail.transactions;

-- Result :
--   Step | Rule                      | Rows left | Rows removed | % of raw
--   0    | Raw data                  | 1,067,371 |            - |       -
--   1    | customer_id not empty     |   824,364 |      243,007 |  22.77%
--   2    | + not cancelled           |   805,620 |       18,744 |   1.76%
--   3    | + quantity > 0            |   805,620 |            0 |   0.00%
--   4    | + price > 0               |   805,549 |           71 |   0.01%
--   5    | + valid product code      |   802,632 |        2,917 |   0.27%
--   6    | + duplicates removed      |   776,577 |       26,055 |   2.44%
--   7    | + cancelled purchases (*) |   770,398 |        6,179 |   0.58%
--   Total removed                    |           |      296,973 |  27.82%
--   (*) step 7 comes from 2.4c / 2.5 (one-to-one matching with cancellations)
--
-- Note   : - Missing customer_id is by far the biggest loss (22.77% of rows).
--          - Step 3 removes 0 rows: every negative-quantity row left after
--            steps 1-2 was already gone. The ~3,456 stock adjustments found in
--            Stage 1 had no customer_id. Rule 3 is kept as a safeguard.
--          - Only 26,055 duplicates are removed here (vs 34,335 in Stage 1),
--            because 8,280 duplicate rows were already removed by rules 1-5.
--          - transactions_clean (rules 1-6): 776,577 rows (72.76% of raw data).
--          - transactions_final (rules 1-7): 770,398 rows (72.18% of raw data).


-- ------------------------------------------------------------
-- 2.2 Building the clean table
-- The raw table is NOT modified; the clean result is saved as a new table.
-- CREATE OR REPLACE lets this query be re-run safely if a rule changes.
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.transactions_clean AS
SELECT DISTINCT                                   -- rule 6: remove exact duplicates
  invoice,
  stock_code,
  description,
  quantity,
  invoice_date,
  price,
  customer_id,
  country,
  quantity * price AS revenue                     -- new column: basis of the Monetary score
FROM onlineretail.transactions
WHERE customer_id IS NOT NULL                     -- rule 1: customer must be identifiable
  AND NOT STARTS_WITH(invoice, 'C')               -- rule 2: exclude cancellations
  AND quantity > 0                                -- rule 3: exclude stock adjustments
  AND price > 0                                   -- rule 4: exclude free items / adjustments
  AND REGEXP_CONTAINS(stock_code, r'^[0-9]{5}');  -- rule 5: products only


-- ============================================================
-- 2.3 Validation
-- Re-run the Stage 1 checks on the clean table:
-- every issue found before should now be gone.
-- ============================================================

-- 2.3.1 Getting to know the clean table
SELECT
  COUNT(*)                    AS total_rows,
  COUNT(DISTINCT invoice)     AS total_invoices,
  COUNT(DISTINCT customer_id) AS total_customers,
  MIN(invoice_date)           AS first_date,
  MAX(invoice_date)           AS last_date
FROM onlineretail.transactions_clean;

-- Expected : total_rows = step6_no_duplicates in 2.1 | total_customers <= 5,942
-- Result   : 776,577 rows | 36,594 invoices | 5,852 customers
--            2009-12-01 07:45 -> 2011-12-09 12:50 UTC
-- Check    : PASSED - total_rows matches step6_no_duplicates (776,577)
-- Note     : vs raw data (Stage 1.1):
--            - invoices : 53,628 -> 36,594 (-17,034), mostly cancellation invoices
--                         and invoices without customer_id
--            - customers: 5,942 -> 5,852 (-90), customers whose transactions
--                         were all removed (e.g. only cancellations / non-products)
--            - date range unchanged -> cleaning did not cut any period


-- 2.3.2 Missing values
SELECT
  COUNT(*)                                                      AS total_rows,
  COUNTIF(customer_id IS NULL)                                  AS missing_customer_id,
  ROUND(SAFE_DIVIDE(COUNTIF(customer_id IS NULL), COUNT(*)) * 100, 2) AS pct_missing_customer_id,
  COUNTIF(description IS NULL)                                  AS missing_description
FROM onlineretail.transactions_clean;

-- Expected : missing_customer_id = 0
-- Result   : 776,577 rows | 0 missing customer | 0% missing customer | 0 missing description
-- Check    : PASSED
-- Note     : the 4,382 rows without description (Stage 1.2) are also gone,
--            although no rule targeted them directly -> they were removed by
--            other rules (most likely rows without customer_id / stock adjustments)


-- 2.3.3 Cancelled transactions and anomalies
SELECT
  COUNTIF(STARTS_WITH(invoice, 'C')) AS cancelled_rows,
  COUNTIF(quantity <= 0)             AS zero_or_negative_qty,
  COUNTIF(price = 0)                 AS zero_price,
  COUNTIF(price < 0)                 AS negative_price
FROM onlineretail.transactions_clean;

-- Expected : all columns = 0
-- Result   : 0 cancelled rows | 0 zero or negative qty
--            0 zero price | 0 negative price
-- Check    : PASSED - rules 2, 3 and 4 work as intended


-- 2.3.4 Non-product stock codes
-- (changed from a list to a count: an empty list can look like a failed query,
--  a clear 0 is easier to read as proof)
SELECT
  COUNTIF(NOT REGEXP_CONTAINS(stock_code, r'^[0-9]{5}')) AS non_product_rows
FROM onlineretail.transactions_clean;

-- Expected : 0
-- Result   : 0 non-product rows
-- Check    : PASSED - rule 5 works as intended


-- 2.3.5 Duplicate rows
SELECT
  COUNT(*)                                      AS total_rows,
  COUNT(DISTINCT TO_JSON_STRING(t))             AS unique_rows,
  COUNT(*) - COUNT(DISTINCT TO_JSON_STRING(t))  AS duplicate_rows
FROM onlineretail.transactions_clean AS t;

-- Expected : duplicate_rows = 0
-- Result   : 776,577 total rows | 776,577 unique rows | 0 duplicate rows
-- Check    : PASSED - rule 6 (SELECT DISTINCT) works as intended


-- 2.3.6 Revenue column
SELECT
  COUNTIF(revenue IS NULL)  AS missing_revenue,
  ROUND(MIN(revenue), 2)    AS min_revenue,
  ROUND(MAX(revenue), 2)    AS max_revenue,
  CAST(ROUND(SUM(revenue), 2) AS NUMERIC) AS total_revenue   -- NUMERIC avoids scientific notation (1.7E7)
FROM onlineretail.transactions_clean;

-- Expected : missing_revenue = 0 | min_revenue > 0
--            total_revenue must equal total_revenue in 03_business_overview.sql (3.1)
-- Result   : 0 missing revenue | min £0.06 | max £168,469.60 | total £17,068,567.97
-- Check    : PASSED
-- Note     : max_revenue (£168,469.60) is extremely large compared to a typical row
--            -> a single row worth ~1% of total revenue; investigated in 2.4


-- ------------------------------------------------------------
-- 2.4 Outlier check: the largest transactions
-- A very large purchase that was cancelled right after
-- still remains here, because rule 2 only removes the cancellation row,
-- not the original purchase. Such rows would inflate a customer's Monetary score.
-- ------------------------------------------------------------
SELECT
  c.invoice,
  c.invoice_date,
  c.customer_id,
  c.stock_code,
  c.description,
  c.quantity,
  ROUND(c.revenue, 2) AS revenue,
  EXISTS (
    SELECT 1
    FROM onlineretail.transactions AS r
    WHERE STARTS_WITH(r.invoice, 'C')
      AND r.customer_id = c.customer_id
      AND r.stock_code  = c.stock_code
      AND r.quantity    = -c.quantity
  ) AS has_matching_cancellation
FROM onlineretail.transactions_clean AS c
ORDER BY c.revenue DESC
LIMIT 10;

-- Result   : top 10 rows by revenue
--   #  | invoice | customer | product                         |    qty |    revenue | cancelled?
--   1  | 581483  | 16446    | PAPER CRAFT, LITTLE BIRDIE      | 80,995 | 168,469.60 | TRUE
--   2  | 541431  | 12346    | MEDIUM CERAMIC TOP STORAGE JAR  | 74,215 |  77,183.60 | TRUE
--   3  | 556444  | 15098    | PICNIC BASKET WICKER 60 PIECES  |     60 |  38,970.00 | TRUE
--   4  | 530715  | 15838    | ROTATING SILVER ANGELS T-LIGHT  |  9,360 |  15,818.40 | TRUE
--   5  | 511465  | 18008    | PINK PAPER PARASOL              |  3,500 |   8,925.00 | FALSE
--   6  | 567423  | 17450    | SET OF TEA COFFEE SUGAR TINS    |  1,412 |   7,144.72 | FALSE
--   7  | 550461  | 15749    | FAIRY CAKE FLANNEL ASSORTED     |  3,114 |   6,539.40 | TRUE
--   8  | 540815  | 15749    | FAIRY CAKE FLANNEL ASSORTED     |  3,114 |   6,539.40 | TRUE
--   9  | 525968  | 15838    | ROTATING SILVER ANGELS T-LIGHT  |  3,120 |   5,179.20 | FALSE
--   10 | 573003  | 14646    | RABBIT NIGHT LIGHT              |  2,400 |   4,992.00 | FALSE
-- Note     : - The 4 largest rows (incl. the £168,469.60 max) were cancelled
--              -> they are NOT real sales but still counted as revenue.
--            - 6 of the top 10 rows have a matching cancellation,
--              worth £313,520.40 (~1.84% of total revenue).
--            - Rows 7 & 8: same customer, product and quantity on two dates,
--              both flagged TRUE -> one cancellation may match two purchases
--              (matching rule can over-flag; see 2.4b).
--            - FALSE rows are large but genuine wholesale orders -> keep.


-- 2.4b How big is the problem overall?
-- Count ALL clean rows that have a matching cancellation, not only the top 10
SELECT
  COUNT(*)                                  AS rows_with_matching_cancellation,
  COUNT(DISTINCT c.customer_id)             AS customers_affected,
  ROUND(SUM(c.revenue), 2)                  AS revenue_affected,
  ROUND(SAFE_DIVIDE(SUM(c.revenue),
        (SELECT SUM(revenue) FROM onlineretail.transactions_clean)) * 100, 2)
                                            AS pct_of_total_revenue
FROM onlineretail.transactions_clean AS c
WHERE EXISTS (
  SELECT 1
  FROM onlineretail.transactions AS r
  WHERE STARTS_WITH(r.invoice, 'C')
    AND r.customer_id = c.customer_id
    AND r.stock_code  = c.stock_code
    AND r.quantity    = -c.quantity
    AND r.invoice_date >= c.invoice_date   -- a cancellation can only happen AFTER the purchase
);

-- Result   : 9,228 rows | 1,505 customers | £731,340.30 | 4.28% of total revenue
-- Note     : This rule can OVER-FLAG: if a customer buys the same product in the
--            same quantity many times (e.g. 12 units every month) and cancels
--            only one order, ALL earlier purchases match that single cancellation.
--            -> a stricter one-to-one matching is tested in 2.4c


-- 2.4c One-to-one matching (stricter)
-- Each cancellation is matched to ONLY ONE purchase:
-- the most recent purchase of the same customer, product and quantity
-- made on or before the cancellation date.
WITH cancellations AS (
  SELECT DISTINCT
    invoice      AS cancel_invoice,
    invoice_date AS cancel_date,
    customer_id,
    stock_code,
    -quantity    AS quantity               -- flip the sign to compare with purchases
  FROM onlineretail.transactions
  WHERE STARTS_WITH(invoice, 'C')
    AND customer_id IS NOT NULL
),
matched AS (
  SELECT
    x.cancel_invoice,
    TO_JSON_STRING(p) AS purchase_key,     -- unique id of the purchase row
    p.customer_id,
    p.revenue
  FROM cancellations AS x
  JOIN onlineretail.transactions_clean AS p
    ON  p.customer_id  = x.customer_id
    AND p.stock_code   = x.stock_code
    AND p.quantity     = x.quantity
    AND p.invoice_date <= x.cancel_date
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY x.cancel_invoice, x.stock_code, x.quantity
    ORDER BY p.invoice_date DESC           -- 1 = most recent purchase before the cancellation
  ) = 1
),
unique_matched AS (                        -- a purchase is counted once even if two cancellations point to it
  SELECT DISTINCT purchase_key, customer_id, revenue
  FROM matched
)
SELECT
  COUNT(*)                         AS rows_matched_one_to_one,
  COUNT(DISTINCT customer_id)      AS customers_affected,
  ROUND(SUM(revenue), 2)           AS revenue_affected,
  ROUND(SAFE_DIVIDE(SUM(revenue),
        (SELECT SUM(revenue) FROM onlineretail.transactions_clean)) * 100, 2)
                                   AS percentage_of_total_revenue
FROM unique_matched;

-- Result   : 6,179 rows | 1,505 customers | £601,508.37 | 3.52% of total revenue
-- Compare  :                 2.4b (loose)   2.4c (one-to-one)   difference
--            rows             9,228          6,179              -3,049
--            customers        1,505          1,505                   0
--            revenue      £731,340.30    £601,508.37        -£129,831.93
-- Note     : - Same number of customers: 1,505 customers (~26%) really did cancel
--              at least one order. The loose rule did not flag wrong customers,
--              it flagged too many ROWS per customer.
--            - 3,049 rows (£129,831.93) flagged by 2.4b were genuine repeat purchases.
-- Decision : add RULE 7 -> remove purchases matched one-to-one with a cancellation
--            (applied in 2.5, output table: onlineretail.transactions_final)


-- ============================================================
-- 2.5 Rule 7: remove purchases that were cancelled
-- transactions_clean (rules 1-6) is kept as it is, so every query above
-- can be re-run and gives the same result. The final table removes the
-- purchases matched one-to-one with a cancellation (same logic as 2.4c).
-- ALL NEXT STAGES (3, 4, 5, 6) USE onlineretail.transactions_final
-- ============================================================

-- 2.5.1 Building the final table
CREATE OR REPLACE TABLE onlineretail.transactions_final AS
WITH cancellations AS (
  SELECT DISTINCT
    invoice      AS cancel_invoice,
    invoice_date AS cancel_date,
    customer_id,
    stock_code,
    -quantity    AS quantity
  FROM onlineretail.transactions
  WHERE STARTS_WITH(invoice, 'C')
    AND customer_id IS NOT NULL
),
matched AS (
  SELECT
    TO_JSON_STRING(p) AS purchase_key
  FROM cancellations AS x
  JOIN onlineretail.transactions_clean AS p
    ON  p.customer_id  = x.customer_id
    AND p.stock_code   = x.stock_code
    AND p.quantity     = x.quantity
    AND p.invoice_date <= x.cancel_date
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY x.cancel_invoice, x.stock_code, x.quantity
    ORDER BY p.invoice_date DESC
  ) = 1
),
cancelled_purchases AS (
  SELECT DISTINCT purchase_key
  FROM matched
)
SELECT c.*
FROM onlineretail.transactions_clean AS c
WHERE TO_JSON_STRING(c) NOT IN (SELECT purchase_key FROM cancelled_purchases);  -- rule 7


-- 2.5.2 Validating the final table
SELECT
  COUNT(*)                                   AS total_rows,
  COUNT(DISTINCT invoice)                    AS total_invoices,
  COUNT(DISTINCT customer_id)                AS total_customers,
  ROUND(MIN(revenue), 2)                     AS min_revenue,
  ROUND(MAX(revenue), 2)                     AS max_revenue,
  CAST(ROUND(SUM(revenue), 2) AS NUMERIC)    AS total_revenue
FROM onlineretail.transactions_final;

-- Expected : total_rows    = 776,577 - 6,179 = 770,398
--            total_revenue = £17,068,567.97 - £601,508.37 = £16,467,059.60
--            total_customers <= 5,852
--            max_revenue drops far below £168,469.60
--            (the 4 cancelled giant orders from 2.4 are gone)
-- Result   : 770,398 rows | 36,329 invoices | 5,839 customers
--            min £0.06 | max £8,925.00 | total £16,467,059.60
-- Check    : PASSED - rows and revenue match the expected values exactly
-- Note     : vs transactions_clean:
--            - invoices : 36,594 -> 36,329 (-265), whole invoices that were cancelled
--            - customers: 5,852 -> 5,839 (-13), customers whose only purchases
--                         were later cancelled -> they never actually bought anything
--            - max revenue: £168,469.60 -> £8,925.00 (PINK PAPER PARASOL, row #5
--                         in 2.4) -> the largest row is now a genuine wholesale order
--
-- FINAL TABLE FOR STAGES 3-6: onlineretail.transactions_final
--   770,398 rows | 36,329 invoices | 5,839 customers | £16,467,059.60 revenue
--   2009-12-01 -> 2011-12-09