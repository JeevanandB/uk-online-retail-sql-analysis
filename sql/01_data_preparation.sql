/* ============================================================================
   01_data_preparation.sql
   Load the raw UCI Online Retail II file and clean it into two tables:
     clean_sales  - one row per valid sales line (merchandise only)
     returns      - one row per cancellation line (invoice numbers starting "C")
   Every step records its row count in prep_row_counts so the before/after
   effect of each rule can be checked.
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- Step 0. Load the raw CSV (produced by scripts/download_data.py).
-- Column names are converted to snake_case. Stock codes are upper-cased because
-- the same product sometimes appears as e.g. "85123a" and "85123A".
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE raw_sales AS
SELECT
    Invoice                         AS invoice_no,
    upper(trim(StockCode))          AS stock_code,
    trim(Description)               AS description,
    Quantity                        AS quantity,
    InvoiceDate                     AS invoice_ts,
    Price                           AS unit_price,
    CAST("Customer ID" AS INTEGER)  AS customer_id,
    Country                         AS country,
    source_sheet
FROM read_csv(
    'data/raw/online_retail_ii.csv',
    header = true,
    types = {'Invoice': 'VARCHAR', 'StockCode': 'VARCHAR', 'Description': 'VARCHAR',
             'Quantity': 'INTEGER', 'InvoiceDate': 'TIMESTAMP', 'Price': 'DECIMAL(12,3)',
             'Customer ID': 'DOUBLE', 'Country': 'VARCHAR', 'source_sheet': 'VARCHAR'}
);

CREATE OR REPLACE TABLE prep_row_counts (step_no INTEGER, step VARCHAR, rows_remaining BIGINT);

INSERT INTO prep_row_counts
SELECT 0, 'Raw rows (both Excel sheets)', count(*) FROM raw_sales;

-- ---------------------------------------------------------------------------
-- Step 1. Remove the overlap between the two Excel sheets.
-- The "Year 2009-2010" sheet runs to 9 Dec 2010, but 1-9 Dec 2010 is repeated
-- at the start of the "Year 2010-2011" sheet. Keep the later sheet's copy.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE step1_no_overlap AS
SELECT * EXCLUDE (source_sheet)
FROM raw_sales
WHERE NOT (source_sheet = 'Year 2009-2010' AND invoice_ts >= TIMESTAMP '2010-12-01');

INSERT INTO prep_row_counts
SELECT 1, 'Remove 1-9 Dec 2010 rows repeated across both sheets', count(*) FROM step1_no_overlap;

-- ---------------------------------------------------------------------------
-- Step 2. Remove exact duplicate rows (every column identical).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE step2_dedup AS
SELECT
    row_number() OVER (ORDER BY invoice_ts, invoice_no, stock_code, quantity, unit_price) AS line_id,
    *
FROM (SELECT DISTINCT * FROM step1_no_overlap);

INSERT INTO prep_row_counts
SELECT 2, 'Remove exact duplicate rows', count(*) FROM step2_dedup;

-- ---------------------------------------------------------------------------
-- Non-merchandise stock codes: postage, carriage, manual adjustments, discounts,
-- bank charges, marketplace fees, bad-debt adjustments, test items and gift
-- vouchers. They are not products, so they are left out of sales and returns.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE MACRO is_non_merchandise(code) AS
       code IN ('POST', 'DOT', 'C2', 'C3', 'M', 'D', 'S', 'B', 'BANK CHARGES',
                'AMAZONFEE', 'CRUK', 'GIFT')
    OR code LIKE 'ADJUST%'
    OR code LIKE 'TEST%'
    OR code LIKE 'GIFT\_0001\_%' ESCAPE '\';

-- ---------------------------------------------------------------------------
-- Returns table: cancellations (invoice numbers starting "C"), merchandise only.
-- Quantities are negative in the source, so they are flipped to positive here.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE returns AS
SELECT
    line_id,
    invoice_no,
    stock_code,
    description,
    -quantity               AS return_quantity,
    unit_price,
    -quantity * unit_price  AS return_value,
    invoice_ts,
    customer_id,
    country
FROM step2_dedup
WHERE invoice_no LIKE 'C%'
  AND NOT is_non_merchandise(stock_code)
  AND quantity < 0
  AND unit_price > 0;

-- ---------------------------------------------------------------------------
-- Step 3. Take cancellations out of the sales data (they now live in returns).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE step3_no_cancellations AS
SELECT * FROM step2_dedup
WHERE invoice_no NOT LIKE 'C%';

INSERT INTO prep_row_counts
SELECT 3, 'Move cancellations (invoice starts "C") to returns table', count(*) FROM step3_no_cancellations;

-- ---------------------------------------------------------------------------
-- Step 4. Remove bad-debt adjustment invoices (invoice numbers starting "A").
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE step4_no_adjustments AS
SELECT * FROM step3_no_cancellations
WHERE invoice_no NOT LIKE 'A%';

INSERT INTO prep_row_counts
SELECT 4, 'Remove bad-debt adjustments (invoice starts "A")', count(*) FROM step4_no_adjustments;

-- ---------------------------------------------------------------------------
-- Step 5. Remove non-merchandise stock codes (postage, fees, manual lines...).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE step5_merchandise AS
SELECT * FROM step4_no_adjustments
WHERE NOT is_non_merchandise(stock_code);

INSERT INTO prep_row_counts
SELECT 5, 'Remove non-merchandise codes (postage, fees, manual, vouchers)', count(*) FROM step5_merchandise;

-- ---------------------------------------------------------------------------
-- Step 6. Remove zero/negative quantities and zero/negative prices.
-- Outside cancellations, negative quantities are stock write-offs ("damaged",
-- "lost") with a price of zero and no customer, so they are not sales.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE step6_positive AS
SELECT *
FROM step5_merchandise
WHERE quantity > 0
  AND unit_price > 0;

INSERT INTO prep_row_counts
SELECT 6, 'Remove zero/negative quantities and prices', count(*) FROM step6_positive;

-- ---------------------------------------------------------------------------
-- Step 7. Remove order-entry corrections: sales lines that the same customer
-- cancelled in full (same product, same quantity) within 24 hours. Without
-- this, two keying errors of 80,995 and 74,215 units - both cancelled within
-- 20 minutes - would appear among the best-selling products.
-- Each cancellation is paired with at most one sale (the latest before it),
-- and the paired cancellation is flagged so return figures stay consistent.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE order_corrections AS
WITH candidate_pairs AS (
    SELECT
        s.line_id AS sale_line_id,
        r.line_id AS return_line_id,
        row_number() OVER (PARTITION BY r.line_id ORDER BY s.invoice_ts DESC, s.line_id) AS rn_return
    FROM step6_positive AS s
    JOIN returns AS r
      ON  r.customer_id     = s.customer_id
      AND r.stock_code      = s.stock_code
      AND r.return_quantity = s.quantity
      AND r.invoice_ts BETWEEN s.invoice_ts AND s.invoice_ts + INTERVAL 24 HOUR
),
one_per_return AS (
    SELECT *,
           row_number() OVER (PARTITION BY sale_line_id ORDER BY return_line_id) AS rn_sale
    FROM candidate_pairs
    WHERE rn_return = 1
)
SELECT sale_line_id, return_line_id
FROM one_per_return
WHERE rn_sale = 1;

ALTER TABLE returns ADD COLUMN is_order_correction BOOLEAN DEFAULT false;

UPDATE returns
SET is_order_correction = true
WHERE line_id IN (SELECT return_line_id FROM order_corrections);

CREATE OR REPLACE TABLE clean_sales AS
SELECT
    *,
    quantity * unit_price AS revenue
FROM step6_positive
WHERE line_id NOT IN (SELECT sale_line_id FROM order_corrections);

INSERT INTO prep_row_counts
SELECT 7, 'Remove sales cancelled in full within 24 hours (order-entry corrections)', count(*)
FROM clean_sales;

-- ---------------------------------------------------------------------------
-- Customer-level analysis only: rows without a Customer ID are kept for revenue
-- and product questions but cannot be used for customer questions.
-- ---------------------------------------------------------------------------
INSERT INTO prep_row_counts
SELECT 8, 'Of which: rows with a Customer ID (used for customer analysis)', count(*)
FROM clean_sales
WHERE customer_id IS NOT NULL;

INSERT INTO prep_row_counts
SELECT 9, 'Returns table: merchandise cancellation lines', count(*)
FROM returns;

INSERT INTO prep_row_counts
SELECT 10, 'Of which: genuine returns (excluding order-entry corrections)', count(*)
FROM returns
WHERE NOT is_order_correction;

-- Tidy up the intermediate tables.
DROP TABLE step1_no_overlap;
DROP TABLE step2_dedup;
DROP TABLE step3_no_cancellations;
DROP TABLE step4_no_adjustments;
DROP TABLE step5_merchandise;
DROP TABLE step6_positive;

-- Before/after row counts. rows_removed is only shown for the cleaning steps.
-- @output: 00_data_preparation_row_counts
SELECT
    step_no,
    step,
    rows_remaining,
    CASE WHEN step_no BETWEEN 1 AND 7
         THEN lag(rows_remaining) OVER (ORDER BY step_no) - rows_remaining
    END AS rows_removed
FROM prep_row_counts
ORDER BY step_no;
