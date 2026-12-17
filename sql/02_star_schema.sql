/* ============================================================================
   02_star_schema.sql
   Build a small star-schema model from clean_sales and returns.

     fact_sales    grain: one invoice line                      (from clean_sales)
     fact_returns  grain: one cancellation line                 (from returns)
     dim_date      one row per calendar day, Dec 2009 - Dec 2011
     dim_product   one row per stock code
     dim_customer  one row per known customer
     dim_country   one row per country

   Keys: date_key is YYYYMMDD; product_key and country_key are surrogate
   integers; customer_key is the source Customer ID (NULL = guest/unknown).
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- dim_date: every day in the trading period, so days without sales still exist.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_date AS
WITH bounds AS (
    SELECT min(invoice_ts)::DATE AS first_day, max(invoice_ts)::DATE AS last_day
    FROM clean_sales
)
SELECT
    CAST(strftime(d, '%Y%m%d') AS INTEGER)   AS date_key,
    d::DATE                                  AS date,
    year(d)                                  AS year,
    quarter(d)                               AS quarter,
    month(d)                                 AS month_no,
    strftime(d, '%b')                        AS month_name,
    date_trunc('month', d)::DATE             AS month_start,
    strftime(d, '%Y-%m')                     AS year_month,
    isodow(d)                                AS day_of_week_no,   -- 1 = Monday
    strftime(d, '%A')                        AS day_of_week,
    isodow(d) IN (6, 7)                      AS is_weekend
FROM bounds,
     generate_series(first_day, last_day, INTERVAL 1 DAY) AS t(d);

-- ---------------------------------------------------------------------------
-- dim_country: country plus a simple region grouping for UK vs international.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_country AS
WITH countries AS (
    SELECT country FROM clean_sales
    UNION
    SELECT country FROM returns
)
SELECT
    row_number() OVER (ORDER BY country)            AS country_key,
    country,
    country = 'United Kingdom'                      AS is_uk,
    CASE
        WHEN country = 'United Kingdom' THEN 'United Kingdom'
        WHEN country IN ('EIRE', 'Germany', 'France', 'Netherlands', 'Spain', 'Belgium',
                         'Switzerland', 'Portugal', 'Italy', 'Norway', 'Sweden', 'Denmark',
                         'Finland', 'Austria', 'Greece', 'Cyprus', 'Poland', 'Iceland',
                         'Malta', 'Lithuania', 'Czech Republic', 'Channel Islands',
                         'European Community')
            THEN 'Europe (excl. UK)'
        WHEN country = 'Unspecified' THEN 'Unspecified'
        ELSE 'Rest of world'
    END                                             AS region
FROM countries;

-- ---------------------------------------------------------------------------
-- dim_product: one row per stock code. Descriptions vary slightly between
-- invoices, so the most frequently used description is taken.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_product AS
WITH codes AS (
    SELECT stock_code, description FROM clean_sales
    UNION ALL
    SELECT stock_code, description FROM returns
),
ranked_descriptions AS (
    SELECT
        stock_code,
        description,
        row_number() OVER (PARTITION BY stock_code
                           ORDER BY count(*) DESC, description) AS rn
    FROM codes
    WHERE description IS NOT NULL
    GROUP BY stock_code, description
)
SELECT
    row_number() OVER (ORDER BY c.stock_code)       AS product_key,
    c.stock_code,
    coalesce(r.description, '(no description)')     AS description
FROM (SELECT DISTINCT stock_code FROM codes) AS c
LEFT JOIN ranked_descriptions AS r
       ON r.stock_code = c.stock_code AND r.rn = 1;

-- ---------------------------------------------------------------------------
-- dim_customer: one row per known customer, with first/last purchase dates
-- (used for new-vs-returning and cohort analysis) and their main country.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_customer AS
WITH customer_country AS (
    SELECT
        customer_id,
        country,
        row_number() OVER (PARTITION BY customer_id ORDER BY count(*) DESC, country) AS rn
    FROM clean_sales
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id, country
)
SELECT
    s.customer_id                                   AS customer_key,
    cc.country                                      AS main_country,
    min(s.invoice_ts)::DATE                         AS first_purchase_date,
    date_trunc('month', min(s.invoice_ts))::DATE    AS first_purchase_month,
    max(s.invoice_ts)::DATE                         AS last_purchase_date
FROM clean_sales AS s
JOIN customer_country AS cc
  ON cc.customer_id = s.customer_id AND cc.rn = 1
WHERE s.customer_id IS NOT NULL
GROUP BY s.customer_id, cc.country;

-- ---------------------------------------------------------------------------
-- fact_sales: one row per invoice line. months_since_first_purchase is stored
-- here so the Power BI cohort heatmap needs no extra logic.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE fact_sales AS
SELECT
    row_number() OVER (ORDER BY s.invoice_ts, s.invoice_no, s.stock_code) AS sales_line_id,
    s.invoice_no,
    CAST(strftime(s.invoice_ts, '%Y%m%d') AS INTEGER)  AS date_key,
    s.invoice_ts,
    hour(s.invoice_ts)                                  AS invoice_hour,
    p.product_key,
    s.customer_id                                       AS customer_key,
    co.country_key,
    s.quantity,
    s.unit_price,
    s.revenue,
    CASE WHEN s.customer_id IS NOT NULL THEN
        date_diff('month', c.first_purchase_month, date_trunc('month', s.invoice_ts))
    END                                                 AS months_since_first_purchase
FROM clean_sales AS s
JOIN dim_product AS p  ON p.stock_code = s.stock_code
JOIN dim_country AS co ON co.country = s.country
LEFT JOIN dim_customer AS c ON c.customer_key = s.customer_id;

-- ---------------------------------------------------------------------------
-- fact_returns: one row per cancellation line, same dimensions as fact_sales.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE fact_returns AS
SELECT
    r.invoice_no,
    CAST(strftime(r.invoice_ts, '%Y%m%d') AS INTEGER)  AS date_key,
    r.invoice_ts,
    p.product_key,
    r.customer_id                                       AS customer_key,
    co.country_key,
    r.return_quantity,
    r.unit_price,
    r.return_value,
    r.is_order_correction   -- true = paired with a sale removed in data preparation
FROM returns AS r
JOIN dim_product AS p  ON p.stock_code = r.stock_code
JOIN dim_country AS co ON co.country = r.country;

-- @output: 00_star_schema_table_sizes
SELECT 'fact_sales' AS table_name, count(*) AS row_count FROM fact_sales
UNION ALL SELECT 'fact_returns', count(*) FROM fact_returns
UNION ALL SELECT 'dim_date',     count(*) FROM dim_date
UNION ALL SELECT 'dim_product',  count(*) FROM dim_product
UNION ALL SELECT 'dim_customer', count(*) FROM dim_customer
UNION ALL SELECT 'dim_country',  count(*) FROM dim_country;
