/* ============================================================================
   Q1. Monthly revenue, orders, average order value and month-on-month growth
   ----------------------------------------------------------------------------
   Question : How do revenue, order count and average order value (AOV) move
              month by month, and how fast is revenue growing?
   Why      : The monthly trend is the first thing a trading team checks; it
              shows seasonality and whether growth comes from more orders or
              bigger orders.
   Answer   : Revenue was almost flat between the two full trading years
              (£9,338,039.92 to £9,471,427.05, +1.4%): orders fell from 19,684
              to 18,897 while average order value rose from £474.40 to £501.21,
              and both years peak in November (£1,442,316.93 in Nov 2011).
   Notes    : Revenue = quantity x unit price (GBP) on cleaned merchandise lines,
              before returns. December 2011 only runs to the 9th, so it is
              flagged as a part month.
   ============================================================================ */

-- @output: 01_monthly_revenue
WITH monthly AS (
    SELECT
        d.month_start,
        sum(f.revenue)                    AS revenue,
        count(DISTINCT f.invoice_no)      AS orders,
        count(DISTINCT f.customer_key)    AS customers
    FROM fact_sales AS f
    JOIN dim_date   AS d ON d.date_key = f.date_key
    GROUP BY d.month_start
)
SELECT
    strftime(month_start, '%Y-%m')                                    AS month,
    round(revenue, 2)                                                 AS revenue,
    orders,
    customers,
    round(revenue / orders, 2)                                        AS avg_order_value,
    round(100.0 * (revenue / lag(revenue) OVER w - 1), 1)             AS mom_revenue_growth_pct,
    round(100.0 * (revenue / lag(revenue, 12) OVER w - 1), 1)         AS yoy_revenue_growth_pct,
    month_start = DATE '2011-12-01'                                   AS is_part_month
FROM monthly
WINDOW w AS (ORDER BY month_start)
ORDER BY month_start;

-- Year totals for the two full trading years (Dec-Nov), for the README.
-- @output: 01_trading_year_totals
WITH yearly AS (
    SELECT
        CASE
            WHEN f.invoice_ts <  TIMESTAMP '2010-12-01' THEN 'Dec 2009 - Nov 2010'
            WHEN f.invoice_ts <  TIMESTAMP '2011-12-01' THEN 'Dec 2010 - Nov 2011'
            ELSE '1-9 Dec 2011 (part month)'
        END                              AS trading_year,
        min(f.invoice_ts)                AS first_sale,
        sum(f.revenue)                   AS revenue,
        count(DISTINCT f.invoice_no)     AS orders,
        count(DISTINCT f.customer_key)   AS customers
    FROM fact_sales AS f
    GROUP BY trading_year
)
SELECT
    trading_year,
    round(revenue, 2)                                        AS revenue,
    orders,
    customers,
    round(revenue / orders, 2)                               AS avg_order_value,
    CASE WHEN trading_year NOT LIKE '1-9 Dec%'   -- no growth figure for the part month
         THEN round(100.0 * (revenue / lag(revenue) OVER (ORDER BY first_sale) - 1), 1)
    END                                                      AS revenue_growth_pct
FROM yearly
ORDER BY first_sale;
