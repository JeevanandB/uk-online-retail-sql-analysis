/* ============================================================================
   Q3. Revenue by country: UK vs international
   ----------------------------------------------------------------------------
   Question : How much revenue comes from the UK compared with other countries,
              and which international markets are largest?
   Why      : A UK retailer deciding where to spend on overseas marketing,
              shipping deals or localised sites needs to know which markets
              already buy, and how much each customer there is worth.
   Answer   : The UK brings in 85.3% of revenue (£16,425,327.30); the other 42
              countries bring in 14.7% (£2,829,622.94), led by EIRE and the
              Netherlands, and international orders are larger on average
              (£855.39 vs £455.18).
   Notes    : Revenue per customer uses only sales with a Customer ID, because
              guest sales cannot be linked to a customer.
   ============================================================================ */

-- @output: 03a_revenue_by_country
WITH by_country AS (
    SELECT
        c.country,
        c.region,
        sum(f.revenue)                    AS revenue,
        count(DISTINCT f.invoice_no)      AS orders,
        count(DISTINCT f.customer_key)    AS customers,
        sum(f.revenue) FILTER (WHERE f.customer_key IS NOT NULL) AS known_customer_revenue
    FROM fact_sales  AS f
    JOIN dim_country AS c ON c.country_key = f.country_key
    GROUP BY c.country, c.region
)
SELECT
    rank() OVER (ORDER BY revenue DESC)                          AS rank,
    country,
    region,
    round(revenue, 2)                                            AS revenue,
    round(100.0 * revenue / sum(revenue) OVER (), 2)             AS pct_of_total_revenue,
    orders,
    customers,
    round(revenue / orders, 2)                                   AS avg_order_value,
    round(known_customer_revenue / nullif(customers, 0), 2)      AS revenue_per_customer
FROM by_country
ORDER BY revenue DESC;

-- @output: 03b_uk_vs_international
WITH by_market AS (
    SELECT
        CASE WHEN c.is_uk THEN 'United Kingdom' ELSE 'International' END AS market,
        sum(f.revenue)                    AS revenue,
        count(DISTINCT f.invoice_no)      AS orders,
        count(DISTINCT f.customer_key)    AS customers,
        sum(f.revenue) FILTER (WHERE f.customer_key IS NOT NULL) AS known_customer_revenue,
        count(DISTINCT c.country)         AS countries
    FROM fact_sales  AS f
    JOIN dim_country AS c ON c.country_key = f.country_key
    GROUP BY market
)
SELECT
    market,
    countries,
    round(revenue, 2)                                    AS revenue,
    round(100.0 * revenue / sum(revenue) OVER (), 1)     AS pct_of_total_revenue,
    orders,
    customers,
    round(revenue / orders, 2)                           AS avg_order_value,
    round(known_customer_revenue / customers, 2)         AS revenue_per_customer
FROM by_market
ORDER BY revenue DESC;
