# UK Online Retail: SQL Sales & Customer Analysis

Ten business questions answered in SQL (DuckDB) on two years of real transactions from a UK online gift retailer, with a star-schema model, charts and a Power BI summary.

> **Data:** this uses the public [UCI Online Retail II dataset](https://archive.ics.uci.edu/dataset/502/online+retail+ii) (CC BY 4.0). It is not data from any employer.

## Key findings

All figures come from the CSV files in [`results/`](results/), produced by the SQL in [`sql/`](sql/). Revenue is quantity × unit price (GBP) on cleaned merchandise lines, before returns.

1. **Revenue was almost flat, but orders got bigger.** Between the two full trading years (Dec–Nov) revenue went from £9,338,039.92 to £9,471,427.05 (+1.4%). Orders fell from 19,684 to 18,897 while average order value rose from £474.40 to £501.21. Both years peak in November ([Q1](sql/questions/01_monthly_revenue.sql)).
2. **A fifth of the range earns most of the money.** The top 20% of products (944 of 4,720) drive 77.7% of revenue ([Q2](sql/questions/02_top_products.sql)).
3. **Revenue depends on a small group of customers.** RFM "Champions" are 26.4% of customers but 71.7% of customer revenue, and the top 1% of customers (59) produce 31.3% ([Q6](sql/questions/06_rfm_segmentation.sql), [Q10](sql/questions/10_customer_lifetime_value.sql)).
4. **Customers who come back carry the business.** Returning customers produce 86.0% of customer revenue, yet only 20.9% of a new cohort buys again the following month and 18.4% are buying in month 12 ([Q4](sql/questions/04_new_vs_returning.sql), [Q5](sql/questions/05_cohort_retention.sql)).
5. **Returns are low overall but concentrated.** Genuine returns cost £365,253.05 (1.9% of sales value), while some products, such as SMALL FAIRY CAKE FRIDGE MAGNETS, lose 53.0% of their sales value to returns ([Q7](sql/questions/07_returns.sql)).

## Screenshots

| | |
|---|---|
| ![Monthly revenue](results/charts/01_monthly_revenue.png) | ![Cohort retention](results/charts/05_cohort_retention.png) |
| ![RFM segments](results/charts/06_rfm_segments.png) | ![Pareto](results/charts/02_pareto_products.png) |
| ![International markets](results/charts/03_international_markets.png) | ![Orders by day and hour](results/charts/09_orders_day_hour.png) |

**Live page:** <https://jeevanandb.github.io/uk-online-retail-sql-analysis/> (findings, dashboard screenshots and charts).

![Power BI report, overview page](results/charts/powerbi_overview.png)

| Products | Retention |
|---|---|
| ![Power BI products page](results/charts/powerbi_products.png) | ![Power BI retention page](results/charts/powerbi_retention.png) |

The Power BI report ([`powerbi/`](powerbi/)) has four pages, all built on explicit DAX measures and filterable by trading year and region:

- **Overview:** KPI cards (revenue, orders, customers, average order value, return rate), monthly revenue and order value, revenue by region, weekday and top international markets.
- **Products:** top 10 products by revenue and by units, the revenue share of the top 20% of products, and the products with the highest returned value.
- **Customers:** new vs returning customers per month, RFM segments, the top 1% share of revenue and an orders heatmap by day and hour.
- **Retention:** the cohort heatmap, a retention curve for months 1 to 12, and month 1, 3, 6 and 12 retention cards that use the same cohort rule as the SQL.

## The ten questions

| # | Question | SQL techniques |
|---|---|---|
| 1 | [Monthly revenue, orders, AOV and month-on-month growth](sql/questions/01_monthly_revenue.sql) | CTE, `LAG` for MoM and YoY |
| 2 | [Top 10 products by revenue and units; Pareto share](sql/questions/02_top_products.sql) | `RANK`, running `SUM() OVER` |
| 3 | [Revenue by country, UK vs international](sql/questions/03_revenue_by_country.sql) | joins to dimensions, share of total with `SUM() OVER ()` |
| 4 | [New vs returning customers per month](sql/questions/04_new_vs_returning.sql) | CTEs, `FILTER` aggregates |
| 5 | [Monthly cohort retention](sql/questions/05_cohort_retention.sql) | cohort keys, `FIRST_VALUE`, weighted summary |
| 6 | [RFM segmentation with named segments](sql/questions/06_rfm_segmentation.sql) | `NTILE(5)`, `CASE` segment rules |
| 7 | [Return rate by product and revenue lost](sql/questions/07_returns.sql) | fact-to-fact comparison through a shared dimension |
| 8 | [Products bought together](sql/questions/08_bought_together.sql) | self-join, support / confidence / lift |
| 9 | [Day-of-week and hour-of-day patterns](sql/questions/09_sales_by_day_and_hour.sql) | date dimension, calendar-day normalisation |
| 10 | [Customer lifetime value and the top 1%](sql/questions/10_customer_lifetime_value.sql) | `QUANTILE_CONT`, `ROW_NUMBER` bands |

Each file starts with the question, why a business cares, and the answer in one sentence.

## Data preparation

[`sql/01_data_preparation.sql`](sql/01_data_preparation.sql) cleans the raw file step by step and records the row count after each rule ([full table](results/00_data_preparation_row_counts.csv)):

| Step | Rows removed | Rows left |
|---|---:|---:|
| Raw rows (both Excel sheets) | | 1,067,371 |
| Remove 1–9 Dec 2010 rows repeated across both sheets | 22,523 | 1,044,848 |
| Remove exact duplicate rows | 11,812 | 1,033,036 |
| Move cancellations (invoice starts "C") to a returns table | 19,104 | 1,013,932 |
| Remove bad-debt adjustments (invoice starts "A") | 6 | 1,013,926 |
| Remove non-merchandise codes (postage, fees, manual, vouchers) | 4,606 | 1,009,320 |
| Remove zero/negative quantities and prices | 5,963 | 1,003,357 |
| Remove sales cancelled in full within 24 hours (order-entry corrections) | 1,331 | 1,002,026 |

Of the 1,002,026 clean sales lines, 775,265 have a Customer ID and are used for customer-level questions; the rest still count towards revenue and product figures.

Two checks worth calling out:
- The two Excel sheets overlap: 1–9 December 2010 appears in both. The repeated rows were confirmed identical before removal.
- Two keying errors (80,995 and 74,215 units, each cancelled within 20 minutes) would otherwise rank among the best-selling products. Step 7 removes any sale that the same customer cancelled in full within 24 hours, and the matching cancellations are flagged so return rates stay consistent.

## Star-schema model

[`sql/02_star_schema.sql`](sql/02_star_schema.sql) builds a small star-schema model used by every question and by Power BI:

| Table | Grain | Rows |
|---|---|---:|
| `fact_sales` | one invoice line | 1,002,026 |
| `fact_returns` | one cancellation line | 17,915 |
| `dim_date` | one day, 1 Dec 2009 – 9 Dec 2011 | 739 |
| `dim_product` | one stock code | 4,739 |
| `dim_customer` | one known customer | 5,851 |
| `dim_country` | one country, with UK flag and region | 43 |

## Skills shown

- **SQL:** CTEs, window functions (`LAG`, `RANK`, `ROW_NUMBER`, `NTILE`, `FIRST_VALUE`, running totals), joins and self-joins, aggregation with `FILTER`, cohort logic and RFM segmentation
- **DuckDB:** SQL run locally against a 1M-row file, macros, Parquet export
- **Python:** a small runner that executes the `.sql` files in order and exports each result to CSV; matplotlib charts
- **Power BI / DAX:** PBIP project with a star-schema semantic model, explicit measures (`DIVIDE`, `CALCULATE`, `DATEADD`, `REMOVEFILTERS`), cohort heatmap and RFM table

## How to run

Needs Python 3.10+ (tested with Python 3.14, DuckDB 2.0.1, pandas 3.1.2, matplotlib 3.11.2).

```bash
pip install -r requirements.txt
python scripts/download_data.py
python scripts/run_analysis.py
```

`download_data.py` fetches the dataset from UCI (about 45 MB) and converts it to CSV; reading the Excel file takes a few minutes the first time. `run_analysis.py` rebuilds the DuckDB database, runs every SQL file, writes `results/*.csv` and `results/charts/*.png`, and exports the model tables for Power BI. It takes under a minute.

To open the Power BI report, follow [`powerbi/BUILD_POWERBI.md`](powerbi/BUILD_POWERBI.md).

## Data source and licence

Chen, D. (2012). *Online Retail II* [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D

The dataset is licensed under [Creative Commons Attribution 4.0 International (CC BY 4.0)](https://creativecommons.org/licenses/by/4.0/legalcode). It contains all transactions of a UK-based, registered non-store online retailer between 1 December 2009 and 9 December 2011; many of its customers are wholesalers. The raw file is not stored in this repository; `scripts/download_data.py` downloads it from UCI.

This is a public dataset. It is not data from any employer.

## Repository structure

```
uk-online-retail-sql-analysis/
├── sql/
│   ├── 01_data_preparation.sql      cleaning rules and before/after row counts
│   ├── 02_star_schema.sql           fact and dimension tables
│   ├── 03_kpi_summary.sql           headline figures (match the Power BI cards)
│   └── questions/                   the ten business questions, one file each
├── scripts/
│   ├── download_data.py             downloads the UCI file
│   ├── run_analysis.py              runs the SQL and exports results
│   └── make_charts.py               draws the charts from results/*.csv
├── results/                         one CSV per query output, plus charts/
├── powerbi/                         PBIP project and BUILD_POWERBI.md
├── docs/                            GitHub Pages site (index.html and images)
├── data/                            created locally, not in git
└── requirements.txt
```
