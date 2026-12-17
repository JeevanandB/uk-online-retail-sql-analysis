/* ============================================================================
   Q10. Customer lifetime value distribution and the top 1%
   ----------------------------------------------------------------------------
   Question : How is total spend per customer distributed over the two years,
              and what share of revenue comes from the top 1% of customers?
   Why      : If revenue is concentrated in a few accounts, losing one of them
              is a real risk, and those accounts justify personal service.
   Answer   : Spend is highly skewed: the median customer spent £853.88 against
              a mean of £2,850.74, and the top 1% of customers (59) produced
              31.3% of customer revenue while the bottom half produced 6.6%.
   Notes    : "Lifetime value" here is historical: total revenue per customer
              from Dec 2009 to Dec 2011, not a forecast. Customer-level
              analysis, so rows without a Customer ID are excluded.
   ============================================================================ */

CREATE OR REPLACE TEMP TABLE customer_value AS
SELECT
    customer_key,
    sum(revenue)                     AS lifetime_revenue,
    count(DISTINCT invoice_no)       AS orders
FROM fact_sales
WHERE customer_key IS NOT NULL
GROUP BY customer_key;

-- @output: 10a_clv_distribution
SELECT
    count(*)                                                       AS customers,
    round(avg(lifetime_revenue), 2)                                AS mean_clv,
    round(quantile_cont(lifetime_revenue, 0.25), 2)                AS p25_clv,
    round(median(lifetime_revenue), 2)                             AS median_clv,
    round(quantile_cont(lifetime_revenue, 0.75), 2)                AS p75_clv,
    round(quantile_cont(lifetime_revenue, 0.90), 2)                AS p90_clv,
    round(quantile_cont(lifetime_revenue, 0.99), 2)                AS p99_clv,
    round(max(lifetime_revenue), 2)                                AS max_clv,
    round(100.0 * count(*) FILTER (WHERE orders = 1) / count(*), 1) AS one_order_customers_pct
FROM customer_value;

-- Revenue share by customer percentile band (customers ranked by spend).
-- @output: 10b_revenue_share_by_customer_band
WITH ranked AS (
    SELECT
        *,
        row_number() OVER (ORDER BY lifetime_revenue DESC, customer_key) AS spend_rank,
        count(*)     OVER ()                               AS customer_count
    FROM customer_value
),
banded AS (
    SELECT
        *,
        CASE
            WHEN spend_rank <= ceil(0.01 * customer_count) THEN '1. Top 1%'
            WHEN spend_rank <= ceil(0.10 * customer_count) THEN '2. Next 9% (top 2-10%)'
            WHEN spend_rank <= ceil(0.50 * customer_count) THEN '3. Next 40% (top 11-50%)'
            ELSE                                                '4. Bottom 50%'
        END AS customer_band
    FROM ranked
)
SELECT
    customer_band,
    count(*)                                                       AS customers,
    round(sum(lifetime_revenue), 2)                                AS revenue,
    round(100.0 * sum(lifetime_revenue) / sum(sum(lifetime_revenue)) OVER (), 1) AS pct_of_revenue,
    round(min(lifetime_revenue), 2)                                AS min_clv_in_band,
    round(avg(lifetime_revenue), 2)                                AS avg_clv_in_band
FROM banded
GROUP BY customer_band
ORDER BY customer_band;

-- Histogram buckets (log-spaced spend bands) for the distribution chart.
-- @output: 10c_clv_histogram
SELECT
    CASE
        WHEN lifetime_revenue <    100 THEN '1. Under 100'
        WHEN lifetime_revenue <    250 THEN '2. 100-249'
        WHEN lifetime_revenue <    500 THEN '3. 250-499'
        WHEN lifetime_revenue <   1000 THEN '4. 500-999'
        WHEN lifetime_revenue <   2500 THEN '5. 1000-2499'
        WHEN lifetime_revenue <   5000 THEN '6. 2500-4999'
        WHEN lifetime_revenue <  10000 THEN '7. 5000-9999'
        ELSE                                '8. 10000+'
    END                                                            AS spend_band_gbp,
    count(*)                                                       AS customers,
    round(sum(lifetime_revenue), 2)                                AS revenue
FROM customer_value
GROUP BY spend_band_gbp
ORDER BY spend_band_gbp;
