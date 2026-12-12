 -- ============================================================
-- Project : Customer Segmentation (RFM) - UCI Online Retail II
-- File    : 05_segment_profile.sql
-- Stage   : 5 - Segment Profiling
-- Author  : Yasyfa Maisun Majidah
-- Purpose : Turn the RFM segments into business findings:
--           which segments matter most, where they are,
--           what they buy, and who to contact first
-- Input   : onlineretail.rfm_segments       (one row per customer + segment)
--           onlineretail.transactions_final (clean transactions, rules 1-7)
-- Output  : onlineretail.segment_summary          (for the dashboard)
--           onlineretail.top_products_by_segment  (for the dashboard)
-- ============================================================


-- ------------------------------------------------------------
-- 5.1 Segment summary
-- Compare each segment's share of CUSTOMERS with its share of REVENUE:
-- a segment with a much bigger revenue share than customer share
-- is the most valuable one.
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.segment_summary AS
SELECT
  segment,
  COUNT(*)                                                       AS total_customers,
  ROUND(COUNT(*) / SUM(COUNT(*)) OVER () * 100, 2)               AS pct_customers,
  ROUND(SUM(monetary), 2)                                        AS total_revenue,
  ROUND(SUM(monetary) / SUM(SUM(monetary)) OVER () * 100, 2)     AS pct_revenue,
  ROUND(AVG(recency), 2)                                         AS avg_recency,
  ROUND(AVG(frequency), 2)                                       AS avg_frequency,
  ROUND(AVG(monetary), 2)                                        AS avg_monetary
FROM onlineretail.rfm_segments
GROUP BY segment;


-- 5.1b Reading the summary (largest revenue first)
-- (ORDER BY is placed here because a saved table has no fixed row order)
SELECT *
FROM onlineretail.segment_summary
ORDER BY total_revenue DESC;

-- Result   :
--   Segment             | Customers | % cust | Revenue        | % rev  | Avg recency
--   Champions           |     1,270 | 21.75% | £11,429,588.98 | 69.41% |       19.92
--   Loyal Customers     |     1,177 | 20.16% |  £2,505,893.30 | 15.22% |       72.51
--   At Risk             |       643 | 11.01% |  £1,481,621.68 |  9.00% |      360.13
--   Hibernating/Lost    |     1,693 | 28.99% |    £598,101.73 |  3.63% |      450.58
--   Potential Loyalists |       327 |  5.60% |    £184,730.57 |  1.12% |       27.48
--   Need Attention      |       235 |  4.02% |    £142,505.09 |  0.87% |      112.06
--   About to Sleep      |       237 |  4.06% |     £57,599.92 |  0.35% |      107.35
--   Promising           |       185 |  3.17% |     £42,426.55 |  0.26% |       34.93
--   New Customers       |        72 |  1.23% |     £24,591.78 |  0.15% |       11.47
--
-- Insight  : 1. Champions: 21.75% of customers -> 69.41% of revenue
--               (revenue share 3.2x their customer share). Losing even part of
--               this group would hit the business hardest.
--            2. Champions + Loyal Customers: 41.91% of customers -> 84.63% of revenue.
--            3. At Risk: 643 customers who generated £1.48M (9.00% of revenue)
--               have been inactive for ~360 days on average -> the biggest
--               recoverable value; first priority for win-back campaigns.
--            4. Hibernating/Lost: the largest group (28.99% of customers) but only
--               3.63% of revenue -> low-cost, automated campaigns only.
--            5. The 5 smallest segments together (Potential Loyalists, Need Attention,
--               About to Sleep, Promising, New Customers) = 18.08% of customers
--               but only 2.75% of revenue -> growth potential, not current value.


-- 5.1c Validating the summary
SELECT
  SUM(total_customers)                          AS total_customers,
  CAST(ROUND(SUM(total_revenue), 2) AS NUMERIC) AS total_revenue,
  ROUND(SUM(pct_customers), 2)                  AS total_pct_customers,
  ROUND(SUM(pct_revenue), 2)                    AS total_pct_revenue
FROM onlineretail.segment_summary;

-- Expected : total_customers = 5,839 | total_revenue = £16,467,059.60
--            both percentages ≈ 100 (tiny differences come from rounding)
-- Result   : 5,839 customers | £16,467,059.60 | 99.99% customers | 100.01% revenue
-- Check    : PASSED - matches transactions_final and 04_rfm.sql;
--            99.99 / 100.01 instead of 100 only because each % is rounded


-- ------------------------------------------------------------
-- 5.2 Country by segment
-- A customer can appear under more than one country, so each customer
-- first gets ONE main country: the country with the highest revenue
-- for that customer (ties broken alphabetically by country name).
-- ------------------------------------------------------------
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
  s.segment,
  COUNT(*)                                                       AS total_customers,
  COUNTIF(n.country = 'United Kingdom')                          AS uk_customers,
  COUNTIF(n.country != 'United Kingdom')                         AS non_uk_customers,
  ROUND(100 * COUNTIF(n.country != 'United Kingdom') / COUNT(*), 2) AS pct_non_uk
FROM onlineretail.rfm_segments AS s
JOIN main_country AS n
  ON s.customer_id = n.customer_id
GROUP BY s.segment
ORDER BY pct_non_uk DESC;

-- Result   :
--   Segment             | Customers | UK    | Non-UK | % non-UK
--   New Customers       |        72 |    61 |     11 |   15.28%
--   Need Attention      |       235 |   212 |     23 |    9.79%
--   Loyal Customers     |     1,177 | 1,062 |    115 |    9.77%
--   Potential Loyalists |       327 |   296 |     31 |    9.48%
--   Champions           |     1,270 | 1,152 |    118 |    9.29%
--   About to Sleep      |       237 |   216 |     21 |    8.86%
--   At Risk             |       643 |   588 |     55 |    8.55%
--   Hibernating/Lost    |     1,693 | 1,567 |    126 |    7.44%
--   Promising           |       185 |   172 |     13 |    7.03%
--   Total               |     5,839 | 5,326 |    513 |    8.79%
-- Check    : PASSED - 5,839 customers in total; 5,326 UK customers matches
--            the UK customer count in 03_business_overview.sql (3.3)
-- Insight  : - Every segment is dominated by UK customers (85% - 93%), so the
--              segments are not driven by geography.
--            - Non-UK customers are only 8.79% of customers, yet international
--              markets bring ~16.5% of revenue (3.3) -> they buy more per customer.
--            - Non-UK share is slightly higher in active segments (Loyal 9.77%,
--              Champions 9.29%) than in inactive ones (Hibernating 7.44%).
--            - New Customers has the highest non-UK share (15.28%), but the group
--              is small (72 customers), so this should not be over-interpreted.


-- 5.2b Validating the main country: exactly one country per customer
SELECT
  (SELECT COUNT(*) FROM (
     SELECT customer_id
     FROM onlineretail.transactions_final
     GROUP BY customer_id, country
     QUALIFY ROW_NUMBER() OVER (
       PARTITION BY customer_id ORDER BY SUM(revenue) DESC, country
     ) = 1
  ))                                                     AS customers_with_main_country,
  (SELECT COUNT(DISTINCT customer_id)
   FROM onlineretail.transactions_final)                 AS unique_customers;

-- Expected : both = 5,839
-- Result   : 5,839 customers with a main country | 5,839 unique customers
-- Check    : PASSED - every customer has exactly one main country


-- ------------------------------------------------------------
-- 5.3 Top 5 products per segment
-- What do Champions buy? What did At Risk customers use to buy?
-- (useful for personalised campaigns, e.g. win-back offers)
-- ------------------------------------------------------------
CREATE OR REPLACE TABLE onlineretail.top_products_by_segment AS
SELECT
  s.segment,
  t.description,
  ROUND(SUM(t.revenue), 2)       AS total_revenue,
  SUM(t.quantity)                AS total_qty,
  ROW_NUMBER() OVER (
    PARTITION BY s.segment
    ORDER BY SUM(t.revenue) DESC, t.description   -- description breaks ties
  )                              AS product_rank
FROM onlineretail.transactions_final AS t
JOIN onlineretail.rfm_segments AS s
  ON t.customer_id = s.customer_id
GROUP BY s.segment, t.description
QUALIFY product_rank <= 5;


-- 5.3b Top products of the two key segments
SELECT *
FROM onlineretail.top_products_by_segment
WHERE segment IN ('Champions', 'At Risk')
ORDER BY segment, product_rank;

-- Result   :
--   Segment   | # | Product                              | Revenue     | Qty
--   At Risk   | 1 | WHITE HANGING HEART T-LIGHT HOLDER   |  £32,181.49 | 12,183
--   At Risk   | 2 | REGENCY CAKESTAND 3 TIER             |  £18,200.55 |  1,541
--   At Risk   | 3 | RED HARMONICA IN BOX                 |   £9,854.92 |  9,120
--   At Risk   | 4 | PAPER CHAIN KIT 50'S CHRISTMAS       |   £8,869.15 |  3,381
--   At Risk   | 5 | FAIRY CAKE FLANNEL ASSORTED COLOUR   |   £8,003.40 |  3,704
--   Champions | 1 | REGENCY CAKESTAND 3 TIER             | £208,646.70 | 18,285
--   Champions | 2 | WHITE HANGING HEART T-LIGHT HOLDER   | £164,481.47 | 61,151
--   Champions | 3 | JUMBO BAG RED RETROSPOT              | £102,989.71 | 57,063
--   Champions | 4 | ASSORTED COLOUR BIRD ORNAMENT        |  £95,613.58 | 60,766
--   Champions | 5 | PARTY BUNTING                        |  £70,107.03 | 16,073
--
--   Top-1 product of the other segments (from the table preview):
--   Loyal Customers     : WHITE HANGING HEART T-LIGHT HOLDER (£32,599.20)
--   Hibernating/Lost    : REGENCY CAKESTAND 3 TIER (£8,463.30)
--   Potential Loyalists : REGENCY CAKESTAND 3 TIER (£2,493.60)
--   Need Attention      : REGENCY CAKESTAND 3 TIER (£1,574.40)
--   About to Sleep      : REGENCY CAKESTAND 3 TIER (£687.45)
--   New Customers       : METAL SIGN TAKE IT OR LEAVE IT (£3,872.80, qty 1,408)
--   Promising           : JUMBO BAG RED RETROSPOT (£447.88)
--
-- Insight  : - Two "hero products" lead almost every segment:
--              REGENCY CAKESTAND 3 TIER (top-1 in 5 of 9 segments) and
--              WHITE HANGING HEART T-LIGHT HOLDER (top-1 in Loyal and At Risk).
--            - At Risk customers used to buy the same favourites as Champions
--              -> a win-back offer built around these two products is relevant
--              to them.
--            - PAPER CHAIN KIT 50'S CHRISTMAS in the At Risk top 5 suggests part of
--              this segment are seasonal Christmas buyers -> contact them before
--              the Sep - Nov peak (see 3.2).
--            - New Customers' top product sold 1,408 units, likely from one or a few
--              bulk buyers in a small group (72 customers) -> not a general trend.


-- 5.3c Validating: every segment should have exactly 5 products
SELECT
  segment,
  COUNT(*) AS total_products
FROM onlineretail.top_products_by_segment
GROUP BY segment
ORDER BY segment;

-- Expected : 9 segments x 5 products = 45 rows
-- Result   : 9 segments, each with 5 products (45 rows)
-- Check    : PASSED


-- ------------------------------------------------------------
-- 5.4 At Risk priority list
-- If the marketing team can only contact 20 customers this week,
-- start with the At Risk customers who spent the most.
-- ------------------------------------------------------------
SELECT
  customer_id,
  recency,
  frequency,
  monetary,
  r_score,
  fm_score
FROM onlineretail.rfm_segments
WHERE segment = 'At Risk'
ORDER BY monetary DESC
LIMIT 20;

-- Result   : top 10 of 20
--   #  | Customer | Recency | Frequency | Monetary   | R | FM
--   1  | 16754    |     373 |        27 | £55,243.59 | 2 | 5.0
--   2  | 13093    |     276 |        55 | £53,868.55 | 2 | 5.0
--   3  | 17850    |     373 |       155 | £51,091.09 | 2 | 5.0
--   4  | 13902    |     633 |         5 | £30,392.46 | 1 | 4.5
--   5  | 15749    |     236 |         2 | £24,850.90 | 2 | 3.5
--   6  | 12482    |     577 |        27 | £21,941.72 | 1 | 5.0
--   7  | 15808    |     307 |        21 | £17,125.80 | 2 | 5.0
--   8  | 13564    |     355 |        36 | £15,767.72 | 2 | 5.0
--   9  | 17448    |     530 |        41 | £14,448.67 | 1 | 5.0
--   10 | 18087    |     291 |        15 | £13,623.12 | 2 | 5.0
-- Insight  : - The top 3 each spent more than £50K and were very frequent buyers
--              (27, 55 and 155 orders) -> customer 17850 placed 155 orders and
--              then stopped for a year: a strong churn signal worth a personal call.
--            - Customer 15749 is the bulk buyer of FAIRY CAKE FLANNEL seen in 2.4:
--              one of the two large orders was cancelled (removed by rule 7),
--              the other is a real sale and remains.
--            - Customers with R = 1 (13902, 12482, 17448) have been inactive for
--              1.5 - 1.7 years -> harder to win back than R = 2 customers.


-- 5.4b How much value do these 20 customers represent?
WITH top_at_risk AS (
  SELECT monetary
  FROM onlineretail.rfm_segments
  WHERE segment = 'At Risk'
  ORDER BY monetary DESC
  LIMIT 20
)
SELECT
  ROUND(SUM(monetary), 2)                                        AS top20_revenue,
  ROUND(SUM(monetary) / (SELECT SUM(monetary)
                         FROM onlineretail.rfm_segments
                         WHERE segment = 'At Risk') * 100, 2)    AS pct_of_at_risk_revenue
FROM top_at_risk;

-- Result   : top 20 revenue £403,162.90 | 27.21% of At Risk revenue
-- Insight  : 20 of 643 At Risk customers (3.1%) represent 27.21% of the segment's
--            past revenue (£403K of £1.48M) -> a small, focused win-back list
--            with a big payoff: personal contact for these 20, automated
--            emails for the rest of the segment

