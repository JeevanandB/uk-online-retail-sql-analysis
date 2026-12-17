/* ============================================================================
   Q7. Return rate by product and revenue lost to returns
   ----------------------------------------------------------------------------
   Question : What share of sales value is returned, how much revenue does that
              cost, and which products are returned most?
   Why      : Returns cost the sale plus handling. Products with a high return
              rate point to quality, description or packaging problems that are
              cheaper to fix than to keep refunding.
   Answer   : Genuine returns cost £365,253.05, 1.9% of sales value; some
              products are returned far more often, such as SMALL FAIRY CAKE
              FRIDGE MAGNETS at 53.0% of sales value.
   Notes    : Returns = cancellation lines (invoice starts "C"), merchandise
              only. Order-entry corrections (sales cancelled in full within 24
              hours - removed from sales in data preparation) are excluded from
              returns too, so both sides of the rate use the same rules.
              Return rate = value returned / value sold. Some returns relate to
              sales made before December 2009, which are not in the data.
   ============================================================================ */

-- @output: 07a_returns_summary
WITH sold AS (
    SELECT sum(revenue) AS sales_value, sum(quantity) AS units_sold FROM fact_sales
),
returned AS (
    SELECT
        sum(return_value)            AS returned_value,
        sum(return_quantity)         AS units_returned,
        count(DISTINCT invoice_no)   AS return_invoices
    FROM fact_returns
    WHERE NOT is_order_correction
)
SELECT
    round(sales_value, 2)                               AS sales_value,
    round(returned_value, 2)                            AS revenue_lost_to_returns,
    round(100.0 * returned_value / sales_value, 2)      AS return_rate_by_value_pct,
    units_sold,
    units_returned,
    round(100.0 * units_returned / units_sold, 2)       AS return_rate_by_units_pct,
    return_invoices
FROM sold, returned;

-- Per-product sales and returns, joined on the product dimension.
CREATE OR REPLACE TEMP TABLE product_returns AS
WITH sold AS (
    SELECT product_key, sum(revenue) AS sales_value, sum(quantity) AS units_sold
    FROM fact_sales
    GROUP BY product_key
),
returned AS (
    SELECT product_key, sum(return_value) AS returned_value, sum(return_quantity) AS units_returned
    FROM fact_returns
    WHERE NOT is_order_correction
    GROUP BY product_key
)
SELECT
    p.stock_code,
    p.description,
    coalesce(s.sales_value, 0)     AS sales_value,
    coalesce(s.units_sold, 0)      AS units_sold,
    coalesce(r.returned_value, 0)  AS returned_value,
    coalesce(r.units_returned, 0)  AS units_returned
FROM dim_product AS p
LEFT JOIN sold     AS s ON s.product_key = p.product_key
LEFT JOIN returned AS r ON r.product_key = p.product_key;

-- Products costing the most in returned value.
-- @output: 07b_top15_products_by_returned_value
SELECT
    rank() OVER (ORDER BY returned_value DESC)               AS rank,
    stock_code,
    description,
    round(returned_value, 2)                                 AS returned_value,
    round(sales_value, 2)                                    AS sales_value,
    round(100.0 * returned_value / nullif(sales_value, 0), 1) AS return_rate_pct
FROM product_returns
ORDER BY returned_value DESC
LIMIT 15;

-- Highest return rates among products with meaningful sales (at least
-- 1,000 units and GBP 5,000 sold), so one-off items do not dominate.
-- @output: 07c_highest_return_rate_products
SELECT
    stock_code,
    description,
    units_sold,
    units_returned,
    round(100.0 * returned_value / sales_value, 1)   AS return_rate_pct,
    round(returned_value, 2)                         AS returned_value
FROM product_returns
WHERE units_sold >= 1000
  AND sales_value >= 5000
ORDER BY returned_value / sales_value DESC
LIMIT 15;
