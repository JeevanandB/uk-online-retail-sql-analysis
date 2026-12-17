/* ============================================================================
   Q6. RFM segmentation
   ----------------------------------------------------------------------------
   Question : How do customers split by Recency (days since last order),
              Frequency (number of orders) and Monetary value (total spend),
              and how much revenue sits in each segment?
   Why      : CRM and email teams need named groups to act on: reward the best
              customers, win back lapsing high-value ones, and stop spending on
              customers who have gone.
   Answer   : Champions are 26.4% of customers (1,544) but 71.7% of customer
              revenue, while 444 lapsing high-value customers ('At risk: high
              value') account for a further 8.1% (£1,347,113.28) and are the
              clearest win-back target.
   Method   : Each measure is scored 1-5 with NTILE(5) (5 = best). Frequency is
              tied for many customers (27.7% placed one order - see Q10), so ties are
              broken by spend. Customer ID is the final tie-breaker so results
              repeat exactly. F and M are averaged into one FM score, then
              segments are named from R and FM. Snapshot date = the day after
              the last invoice (10 Dec 2011).
   ============================================================================ */

-- Customer-level RFM table. Kept as a table because the Power BI report uses it.
CREATE OR REPLACE TABLE customer_rfm AS
WITH snapshot AS (
    SELECT max(invoice_ts)::DATE + 1 AS snapshot_date FROM fact_sales
),
rfm_raw AS (
    SELECT
        f.customer_key,
        date_diff('day', max(f.invoice_ts)::DATE, any_value(s.snapshot_date)) AS recency_days,
        count(DISTINCT f.invoice_no)                                         AS frequency,
        sum(f.revenue)                                                       AS monetary
    FROM fact_sales AS f
    CROSS JOIN snapshot AS s
    WHERE f.customer_key IS NOT NULL
    GROUP BY f.customer_key
),
scored AS (
    SELECT
        *,
        ntile(5) OVER (ORDER BY recency_days DESC, customer_key) AS r_score,  -- most recent = 5
        ntile(5) OVER (ORDER BY frequency, monetary, customer_key) AS f_score,
        ntile(5) OVER (ORDER BY monetary, customer_key)     AS m_score
    FROM rfm_raw
),
combined AS (
    SELECT *, round((f_score + m_score) / 2.0) AS fm_score   -- 1.5 rounds to 2
    FROM scored
)
SELECT
    customer_key,
    recency_days,
    frequency,
    round(monetary, 2)                       AS monetary,
    r_score,
    f_score,
    m_score,
    CAST(fm_score AS INTEGER)                AS fm_score,
    CASE
        WHEN r_score >= 4 AND fm_score >= 4 THEN 'Champions'
        WHEN r_score >= 3 AND fm_score >= 3 THEN 'Loyal customers'
        WHEN r_score >= 4                   THEN 'Recent low spenders'
        WHEN r_score = 3                    THEN 'Needs attention'
        WHEN fm_score >= 4                  THEN 'At risk: high value'
        WHEN fm_score = 3                   THEN 'At risk'
        ELSE                                     'Lapsed'
    END                                      AS segment
FROM combined;

-- @output: 06_rfm_segments
SELECT
    segment,
    count(*)                                                    AS customers,
    round(100.0 * count(*) / sum(count(*)) OVER (), 1)          AS pct_of_customers,
    round(sum(monetary), 2)                                     AS revenue,
    round(100.0 * sum(monetary) / sum(sum(monetary)) OVER (), 1) AS pct_of_revenue,
    round(avg(recency_days), 0)                                 AS avg_recency_days,
    round(avg(frequency), 1)                                    AS avg_orders,
    round(avg(monetary), 2)                                     AS avg_spend
FROM customer_rfm
GROUP BY segment
ORDER BY revenue DESC;
