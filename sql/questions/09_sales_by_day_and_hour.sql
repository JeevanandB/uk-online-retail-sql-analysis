/* ============================================================================
   Q9. Day-of-week and hour-of-day sales patterns
   ----------------------------------------------------------------------------
   Question : On which days and at what times of day are orders placed?
   Why      : Timing drives staffing for customer service and order
              picking, and the best slots for emails and site changes.
   Answer   : Thursday is the busiest day (20.6% of revenue), Saturday is
              effectively closed (30 orders on 1 trading day in two years), and
              the 12:00-12:59 hour takes the most orders (16.1%).
   Notes    : Order counts use distinct invoices. Times are as recorded in the
              source data.
   ============================================================================ */

-- @output: 09a_sales_by_day_of_week
WITH by_day AS (
    SELECT
        d.day_of_week_no,
        d.day_of_week,
        sum(f.revenue)                 AS revenue,
        count(DISTINCT f.invoice_no)   AS orders,
        count(DISTINCT d.date)         AS trading_days
    FROM fact_sales AS f
    JOIN dim_date   AS d ON d.date_key = f.date_key
    GROUP BY d.day_of_week_no, d.day_of_week
),
calendar_days AS (
    -- How many of each weekday fall in the period (traded on or not).
    SELECT day_of_week_no, count(*) AS days_in_period
    FROM dim_date
    GROUP BY day_of_week_no
)
SELECT
    b.day_of_week,
    round(b.revenue, 2)                                       AS revenue,
    round(100.0 * b.revenue / sum(b.revenue) OVER (), 1)      AS pct_of_revenue,
    b.orders,
    b.trading_days,
    c.days_in_period,
    round(b.revenue / b.trading_days, 2)                      AS revenue_per_trading_day
FROM by_day AS b
JOIN calendar_days AS c USING (day_of_week_no)
ORDER BY b.day_of_week_no;

-- @output: 09b_sales_by_hour
SELECT
    invoice_hour                                            AS hour,
    round(sum(revenue), 2)                                  AS revenue,
    count(DISTINCT invoice_no)                              AS orders,
    round(100.0 * count(DISTINCT invoice_no)
          / sum(count(DISTINCT invoice_no)) OVER (), 1)     AS pct_of_orders
FROM fact_sales
GROUP BY invoice_hour
ORDER BY invoice_hour;

-- Day x hour grid of order counts, for the heatmap chart.
-- @output: 09c_orders_day_by_hour
SELECT
    d.day_of_week_no,
    d.day_of_week,
    f.invoice_hour                 AS hour,
    count(DISTINCT f.invoice_no)   AS orders
FROM fact_sales AS f
JOIN dim_date   AS d ON d.date_key = f.date_key
GROUP BY d.day_of_week_no, d.day_of_week, f.invoice_hour
ORDER BY d.day_of_week_no, hour;
