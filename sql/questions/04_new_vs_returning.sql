/* ============================================================================
   Q4. New vs returning customers per month
   ----------------------------------------------------------------------------
   Question : Each month, how many customers are buying for the first time and
              how many have bought before, and how much revenue does each group
              bring in?
   Why      : Growth that depends on new customers is expensive to sustain.
              The split shows whether the business is keeping the customers it
              wins, and when acquisition peaks.
   Answer   : From January 2010 to November 2011, returning customers produced
              86.0% of customer revenue and spent more per active month than
              new customers (£707.57 vs £449.22).
   Notes    : Customer-level analysis, so rows without a Customer ID are
              excluded. The data starts in December 2009, so every customer in
              that month counts as "new" - December 2009 is left out of the
              summary for that reason.
   ============================================================================ */

-- @output: 04_new_vs_returning_by_month
WITH customer_months AS (
    -- One row per customer per month they bought in.
    SELECT
        f.customer_key,
        d.month_start,
        sum(f.revenue) AS revenue
    FROM fact_sales AS f
    JOIN dim_date   AS d ON d.date_key = f.date_key
    WHERE f.customer_key IS NOT NULL
    GROUP BY f.customer_key, d.month_start
),
labelled AS (
    SELECT
        cm.*,
        CASE WHEN cm.month_start = c.first_purchase_month THEN 'New' ELSE 'Returning' END AS customer_type
    FROM customer_months AS cm
    JOIN dim_customer    AS c ON c.customer_key = cm.customer_key
)
SELECT
    strftime(month_start, '%Y-%m')                                        AS month,
    count(*) FILTER (WHERE customer_type = 'New')                         AS new_customers,
    count(*) FILTER (WHERE customer_type = 'Returning')                   AS returning_customers,
    round(100.0 * count(*) FILTER (WHERE customer_type = 'Returning') / count(*), 1)
                                                                          AS returning_pct_of_customers,
    round(sum(revenue) FILTER (WHERE customer_type = 'New'), 2)           AS new_customer_revenue,
    round(sum(revenue) FILTER (WHERE customer_type = 'Returning'), 2)     AS returning_customer_revenue,
    round(100.0 * sum(revenue) FILTER (WHERE customer_type = 'Returning') / sum(revenue), 1)
                                                                          AS returning_pct_of_revenue
FROM labelled
GROUP BY month_start
ORDER BY month_start;

-- Summary for the two full trading years (December 2009 excluded, see notes).
-- @output: 04_new_vs_returning_summary
WITH customer_months AS (
    SELECT f.customer_key, d.month_start, sum(f.revenue) AS revenue
    FROM fact_sales AS f
    JOIN dim_date   AS d ON d.date_key = f.date_key
    WHERE f.customer_key IS NOT NULL
    GROUP BY f.customer_key, d.month_start
)
SELECT
    CASE WHEN cm.month_start = c.first_purchase_month THEN 'New' ELSE 'Returning' END AS customer_type,
    count(*)                                               AS customer_months,
    round(sum(cm.revenue), 2)                              AS revenue,
    round(100.0 * sum(cm.revenue) / sum(sum(cm.revenue)) OVER (), 1) AS pct_of_revenue,
    round(avg(cm.revenue), 2)                              AS avg_monthly_spend_per_customer
FROM customer_months AS cm
JOIN dim_customer    AS c ON c.customer_key = cm.customer_key
WHERE cm.month_start BETWEEN DATE '2010-01-01' AND DATE '2011-11-01'
GROUP BY customer_type
ORDER BY customer_type;
