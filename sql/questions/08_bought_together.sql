/* ============================================================================
   Q8. Products frequently bought together
   ----------------------------------------------------------------------------
   Question : Which pairs of products appear on the same order most often?
   Why      : Strong pairs are candidates for bundles, "customers also bought"
              recommendations and placing items together on the website.
   Answer   : JUMBO BAG PINK POLKADOT and JUMBO BAG RED RETROSPOT appear
              together on 1,423 orders (3.61% of all orders, lift 6.3); the
              strongest link in the top 20 is the GREEN and ROSES REGENCY
              TEACUP AND SAUCER pair (lift 21.1).
   Method   : Simple pair counting on orders (invoices).
                support    = orders with both products / all orders
                confidence = orders with both / orders with product A
                lift       = confidence / share of orders containing product B
              Lift above 1 means the pair occurs together more often than
              chance would suggest. Pairs must appear on at least 300 orders.
   ============================================================================ */

-- @output: 08_top_product_pairs
WITH order_products AS (
    -- One row per order and product (a product can appear on several lines).
    SELECT DISTINCT invoice_no, product_key
    FROM fact_sales
),
total AS (
    SELECT count(DISTINCT invoice_no) AS orders FROM order_products
),
product_orders AS (
    SELECT product_key, count(*) AS orders_with_product
    FROM order_products
    GROUP BY product_key
),
pairs AS (
    -- Self-join; a.product_key < b.product_key keeps each pair once.
    SELECT a.product_key AS product_a, b.product_key AS product_b, count(*) AS orders_with_pair
    FROM order_products AS a
    JOIN order_products AS b
      ON  a.invoice_no  = b.invoice_no
      AND a.product_key < b.product_key
    GROUP BY a.product_key, b.product_key
    HAVING count(*) >= 300
)
SELECT
    rank() OVER (ORDER BY pr.orders_with_pair DESC)                        AS rank,
    pa.description                                                         AS product_a,
    pb.description                                                         AS product_b,
    pr.orders_with_pair,
    round(100.0 * pr.orders_with_pair / t.orders, 2)                       AS support_pct,
    round(100.0 * pr.orders_with_pair / oa.orders_with_product, 1)         AS confidence_a_to_b_pct,
    round(100.0 * pr.orders_with_pair / ob.orders_with_product, 1)         AS confidence_b_to_a_pct,
    round((pr.orders_with_pair::DOUBLE / oa.orders_with_product)
          / (ob.orders_with_product::DOUBLE / t.orders), 1)                AS lift
FROM pairs AS pr
CROSS JOIN total AS t
JOIN product_orders AS oa ON oa.product_key = pr.product_a
JOIN product_orders AS ob ON ob.product_key = pr.product_b
JOIN dim_product    AS pa ON pa.product_key = pr.product_a
JOIN dim_product    AS pb ON pb.product_key = pr.product_b
ORDER BY pr.orders_with_pair DESC
LIMIT 20;
