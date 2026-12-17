/* ============================================================================
   Q5. Monthly cohort retention
   ----------------------------------------------------------------------------
   Question : Of the customers who first bought in a given month, what share
              bought again 1, 2, 3 ... months later?
   Why      : Retention by cohort separates "are we keeping customers?" from
              "are we winning new ones?". It shows when customers drop off and
              whether newer cohorts behave better or worse than older ones.
   Answer   : Across cohorts from January 2010 onwards, 20.9% of customers buy
              again in their first month after joining and 18.4% are buying in
              month 12, so retention drops quickly and then holds steady at
              roughly one in five.
   Notes    : Customer-level analysis (rows without a Customer ID excluded).
              December 2009 is the first month in the data, so that cohort also
              contains customers who first bought before the data starts, and
              is left out of the retention summary.
              Cohorts after Nov 2011 are not shown (December 2011 is a part month).
   ============================================================================ */

-- @output: 05_cohort_retention
WITH activity AS (
    -- Distinct customer x months-since-first-purchase pairs.
    SELECT DISTINCT
        c.first_purchase_month              AS cohort_month,
        f.customer_key,
        f.months_since_first_purchase       AS months_since_first
    FROM fact_sales   AS f
    JOIN dim_customer AS c ON c.customer_key = f.customer_key
),
cohort_counts AS (
    SELECT
        cohort_month,
        months_since_first,
        count(*) AS active_customers
    FROM activity
    GROUP BY cohort_month, months_since_first
)
SELECT
    strftime(cohort_month, '%Y-%m')                                       AS cohort_month,
    months_since_first,
    active_customers,
    first_value(active_customers) OVER w                                  AS cohort_size,
    round(100.0 * active_customers / first_value(active_customers) OVER w, 1) AS retention_pct
FROM cohort_counts
WHERE cohort_month <= DATE '2011-11-01'
WINDOW w AS (PARTITION BY cohort_month ORDER BY months_since_first)
ORDER BY cohort_month, months_since_first;

-- Retention at months 1, 3, 6 and 12, pooled across cohorts (weighted by
-- cohort size). Only cohorts that have reached that month by November 2011
-- are included, and the December 2009 cohort is left out because it mixes in
-- customers who first bought before the data starts.
-- @output: 05_retention_summary
WITH activity AS (
    SELECT DISTINCT
        c.first_purchase_month          AS cohort_month,
        f.customer_key,
        f.months_since_first_purchase   AS months_since_first
    FROM fact_sales   AS f
    JOIN dim_customer AS c ON c.customer_key = f.customer_key
),
cohort_sizes AS (
    SELECT cohort_month, count(*) AS cohort_size
    FROM activity
    WHERE months_since_first = 0
    GROUP BY cohort_month
),
checkpoints AS (
    SELECT unnest([1, 3, 6, 12]) AS months_since_first
),
per_cohort AS (
    SELECT
        k.months_since_first,
        s.cohort_month,
        s.cohort_size,
        count(a.customer_key) AS active_customers
    FROM checkpoints  AS k
    JOIN cohort_sizes AS s
      ON s.cohort_month > DATE '2009-12-01'
     AND s.cohort_month + to_months(k.months_since_first) <= DATE '2011-11-01'
    LEFT JOIN activity AS a
      ON a.cohort_month = s.cohort_month
     AND a.months_since_first = k.months_since_first
    GROUP BY k.months_since_first, s.cohort_month, s.cohort_size
)
SELECT
    months_since_first,
    count(*)                                                   AS cohorts_included,
    sum(cohort_size)                                           AS customers_in_cohorts,
    sum(active_customers)                                      AS customers_active,
    round(100.0 * sum(active_customers) / sum(cohort_size), 1) AS retention_pct
FROM per_cohort
GROUP BY months_since_first
ORDER BY months_since_first;
