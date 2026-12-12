-- ============================================================
-- Project : Customer Segmentation (RFM) - UCI Online Retail II
-- File    : 01_exploration.sql
-- Stage   : 1 - Data Exploration (data quality check)
-- Author  : Yasyfa Maisun Majidah
-- Purpose : Understand the raw data and find quality issues
--           BEFORE any cleaning or analysis is done
-- Input   : onlineretail.transactions (raw data, 1 row = 1 product in 1 invoice)
-- Output  : none (read-only queries)
-- ============================================================


-- ------------------------------------------------------------
-- 1.1 Getting to know the table
-- How big is the data and what period does it cover?
-- ------------------------------------------------------------
SELECT
  COUNT(*)                    AS total_rows,
  COUNT(DISTINCT invoice)     AS total_invoices,
  COUNT(DISTINCT customer_id) AS total_customers,   -- COUNT(DISTINCT) ignores NULL
  MIN(invoice_date)           AS first_date,
  MAX(invoice_date)           AS last_date
FROM onlineretail.transactions;

-- Result : 1,067,371 rows | 53,628 invoices | 5,942 customers (non-null)
--          2009-12-01 07:45 -> 2011-12-09 12:50 UTC
-- Note   : December 2011 only covers 9 days -> partial month,
--          must be flagged in monthly trend analysis


-- ------------------------------------------------------------
-- 1.2 Counting missing values
-- RFM is calculated per customer, so rows without customer_id are critical
-- ------------------------------------------------------------
SELECT
  COUNT(*)                                                      AS total_rows,
  COUNTIF(customer_id IS NULL)                                  AS missing_customer_id,
  ROUND(SAFE_DIVIDE(COUNTIF(customer_id IS NULL), COUNT(*)) * 100, 2) AS percentage_missing_customer_id,
  COUNTIF(description IS NULL)                                  AS missing_description
FROM onlineretail.transactions;

-- Result : 243,007 rows (22.77%) have no customer_id
--          4,382 rows have no description
-- Decision: rows without customer_id cannot be used for RFM -> exclude in Stage 2


-- ------------------------------------------------------------
-- 1.3 Counting cancelled transactions and anomalies
-- Invoice starting with 'C' = cancellation
-- ------------------------------------------------------------
SELECT
  COUNTIF(STARTS_WITH(invoice, 'C'))                            AS cancelled_rows,
  COUNTIF(quantity <= 0)                                        AS zero_or_negative_qty,
  COUNTIF(quantity <= 0 AND NOT STARTS_WITH(invoice, 'C'))      AS negative_qty_not_cancelled,
  COUNTIF(price = 0)                                            AS zero_price,
  COUNTIF(price < 0)                                            AS negative_price
FROM onlineretail.transactions;

-- Result : 19,494 cancelled rows | 22,950 rows with qty <= 0
--          6,202 rows with price = 0 | 5 rows with negative price
-- Note   : about 3,456 rows have negative qty but are NOT cancellations
--          -> likely internal stock adjustments (damaged / lost items)
-- Decision: keep only qty > 0, price > 0, and non-cancelled invoices


-- ------------------------------------------------------------
-- 1.4 Finding non-product stock codes
-- A normal product code starts with 5 digits (e.g. 85123A, 22423)
-- ------------------------------------------------------------
SELECT
  stock_code,
  ANY_VALUE(description) AS sample_description,
  COUNT(*)               AS total_rows
FROM onlineretail.transactions
WHERE NOT REGEXP_CONTAINS(stock_code, r'^[0-9]{5}')
GROUP BY stock_code
ORDER BY total_rows DESC
LIMIT 30;

-- Result : top codes are not products, e.g.
--          POST / DOT / C2 (CARRIAGE), M (manual),D (Discount), S (samples),
--          BANK CHARGES, ADJUST, AMAZONFEE
-- Decision: keep only stock codes starting with 5 digits
--          (postage & fees would inflate the Monetary score)


-- 1.4b How much data do these non-product codes represent in total?
SELECT
  COUNT(DISTINCT stock_code) AS non_product_codes,
  COUNT(*)                   AS non_product_rows
FROM onlineretail.transactions
WHERE NOT REGEXP_CONTAINS(stock_code, r'^[0-9]{5}');

-- Result : 62 non-product codes | 6093 non product rows


-- ------------------------------------------------------------
-- 1.5 Counting duplicate rows
-- TO_JSON_STRING(t) turns the whole row into one text,
-- so identical rows produce identical text
-- ------------------------------------------------------------
SELECT
  COUNT(*)                                      AS total_rows,
  COUNT(DISTINCT TO_JSON_STRING(t))             AS unique_rows,
  COUNT(*) - COUNT(DISTINCT TO_JSON_STRING(t))  AS duplicate_rows
FROM onlineretail.transactions AS t;

-- Result : 34,335 duplicate rows (identical in every column)
-- Decision: treat as system double-entries -> remove with SELECT DISTINCT in Stage 2

