/* ============================================================================
   Q2. Top products and the Pareto (80/20) check
   ----------------------------------------------------------------------------
   Question : Which 10 products earn the most revenue, which 10 sell the most
              units, and what share of revenue do the top 20% of products drive?
   Why      : Buying, stock and marketing effort should follow the products that
              matter most. If a small set of products drives most revenue, it
              needs protecting from stock-outs.
   Answer   : REGENCY CAKESTAND 3 TIER earns the most revenue (£328,434.22,
              1.71% of the total), WORLD WAR 2 GLIDERS ASSTD DESIGNS sells the
              most units (106,043), and the top 20% of products (944 of 4,720)
              drive 77.7% of revenue.
   ============================================================================ */

-- Revenue and units per product, ranked both ways.
CREATE OR REPLACE TEMP TABLE product_totals AS
SELECT
    p.stock_code,
    p.description,
    sum(f.revenue)                                    AS revenue,
    sum(f.quantity)                                   AS units_sold,
    count(DISTINCT f.invoice_no)                      AS orders,
    rank() OVER (ORDER BY sum(f.revenue)  DESC)       AS revenue_rank,
    rank() OVER (ORDER BY sum(f.quantity) DESC)       AS units_rank
FROM fact_sales  AS f
JOIN dim_product AS p ON p.product_key = f.product_key
GROUP BY p.stock_code, p.description;

-- @output: 02a_top10_products_by_revenue
SELECT
    revenue_rank AS rank,
    stock_code,
    description,
    round(revenue, 2)                                              AS revenue,
    round(100.0 * revenue / (SELECT sum(revenue) FROM product_totals), 2) AS pct_of_total_revenue,
    units_sold
FROM product_totals
WHERE revenue_rank <= 10
ORDER BY revenue_rank;

-- @output: 02b_top10_products_by_units
SELECT
    units_rank AS rank,
    stock_code,
    description,
    units_sold,
    round(revenue, 2)                     AS revenue,
    round(revenue / units_sold, 2)        AS avg_unit_price
FROM product_totals
WHERE units_rank <= 10
ORDER BY units_rank;

-- Pareto: cumulative revenue share as products are added from best to worst.
CREATE OR REPLACE TEMP TABLE pareto AS
SELECT
    stock_code,
    revenue,
    row_number() OVER (ORDER BY revenue DESC, stock_code)                 AS product_rank,
    count(*)     OVER ()                                                  AS product_count,
    sum(revenue) OVER (ORDER BY revenue DESC, stock_code)
        / sum(revenue) OVER ()                                            AS cumulative_share
FROM product_totals;

-- @output: 02c_pareto_summary
SELECT
    max(product_count)                                                       AS products_sold,
    ceil(0.2 * max(product_count))::INTEGER                                  AS top_20pct_product_count,
    round(100 * max(cumulative_share) FILTER (
        WHERE product_rank <= ceil(0.2 * product_count)), 1)                 AS top_20pct_revenue_share_pct,
    min(product_rank) FILTER (WHERE cumulative_share >= 0.8)                 AS products_needed_for_80pct_revenue,
    round(100.0 * min(product_rank) FILTER (WHERE cumulative_share >= 0.8)
          / max(product_count), 1)                                           AS pct_of_products_for_80pct_revenue
FROM pareto;

-- One row per percentile of the product range, for the Pareto chart.
-- @output: 02d_pareto_curve
SELECT
    ceil(100.0 * product_rank / product_count)::INTEGER   AS pct_of_products,
    round(100 * max(cumulative_share), 2)                 AS cumulative_revenue_pct
FROM pareto
GROUP BY 1
ORDER BY 1;
