/* ============================================================================
   03_kpi_summary.sql
   Headline figures for the whole period (1 Dec 2009 - 9 Dec 2011). These are
   the same definitions as the DAX measures on the Power BI KPI cards, so the
   report can be checked against this file's output.
   ============================================================================ */

-- @output: 00_kpi_summary
WITH sales AS (
    SELECT
        sum(revenue)                                 AS revenue,
        count(DISTINCT invoice_no)                   AS orders,
        count(DISTINCT customer_key)                 AS customers,
        sum(quantity)                                AS units_sold
    FROM fact_sales
),
returned AS (
    SELECT sum(return_value) AS returned_value
    FROM fact_returns
    WHERE NOT is_order_correction
)
SELECT
    round(revenue, 2)                                AS revenue,
    orders,
    customers,
    round(revenue / orders, 2)                       AS avg_order_value,
    units_sold,
    round(returned_value, 2)                         AS returned_value,
    round(100.0 * returned_value / revenue, 2)       AS return_rate_pct
FROM sales, returned;
