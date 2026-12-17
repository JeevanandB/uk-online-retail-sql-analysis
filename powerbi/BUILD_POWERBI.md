# Opening and finishing the Power BI report

The project is in Power BI Project (PBIP) format: plain-text files that diff well in git.

- `UKOnlineRetail.pbip` – open this file in Power BI Desktop
- `UKOnlineRetail.SemanticModel/` – the model in TMDL: 6 tables, 8 relationships, 26 DAX measures and a trading-year column
- `UKOnlineRetail.Report/` – the report in PBIR: 4 pages (Overview, Products, Customers, Retention) and a custom theme

The model and report files were generated as text. The model was checked by loading it into the Tabular Object Model and the report passed `pbi report validate`. The project was then opened from a fresh clone in Power BI Desktop (version 2.161). After a refresh, the KPI cards, the RFM matrix and the cohort heatmap showed the same figures as the SQL results. Steps 4–6 below are the checks to repeat on your machine.

## 1. Build the data (once)

From the repository folder:

```
pip install -r requirements.txt
python scripts/download_data.py
python scripts/run_analysis.py
```

This creates `data/model/` with six Parquet files (`fact_sales`, `fact_returns`, `dim_date`, `dim_product`, `dim_customer`, `dim_country`). The report imports these.

## 2. Open the project

1. Open Power BI Desktop (Windows).
2. **File → Open report → Browse reports**, choose `powerbi/UKOnlineRetail.pbip`.
3. If Desktop says it cannot open the project, go to **File → Options and settings → Options → Preview features**, tick **Power BI Project (.pbip) save option**, **Store semantic model using TMDL format** and **Store reports using enhanced metadata format (PBIR)**, restart Desktop and try again. (Recent versions have these switched on already.)

## 3. Point the model at your data folder

The model reads the Parquet files from a folder set in the `DataFolder` parameter. Its default is `C:\uk-online-retail-sql-analysis\data\model\`, which will not match your machine.

1. **Home → Transform data → Edit parameters**.
2. Set **DataFolder** to the full path of your `data\model\` folder, **ending with a backslash**, for example
   `C:\Users\<you>\Documents\uk-online-retail-sql-analysis\data\model\`
3. Click **OK**, then **Apply changes** in the yellow bar (or **Home → Refresh**). Loading takes under a minute.

## 4. Check the numbers against the SQL

Compare the KPI cards with `results/00_kpi_summary.csv`. To see full figures on a card, select it and set **Format → Visual → Callout value → Display units** to **None**.

| Card | Expected value | Source column in `00_kpi_summary.csv` |
|---|---|---|
| Revenue | £19,254,950 | `revenue` (19254950.24) |
| Orders | 39,393 | `orders` |
| Customers | 5,851 | `customers` |
| Average Order Value | £488.79 | `avg_order_value` |
| Return Rate | 1.90% | `return_rate_pct` (1.9) |

On the RFM table, the **Champions** row should show 1,544 customers and 71.7% (`results/06_rfm_segments.csv`). On the retention page, the 2010-01 cohort at month 1 should show 21.2% (`results/05_cohort_retention.csv`).

## 5. Check each visual (and fix by hand if needed)

If a visual shows an error or looks wrong, delete it and rebuild it from this list. Every value uses a measure from the model; do not drag raw numeric columns into visuals.

**Page 1 – Overview** (1280 × 720)

| Visual | Type | Fields |
|---|---|---|
| Title | Text box | "UK online retailer: sales summary, Dec 2009 - Dec 2011" |
| 5 KPI cards | Card | `Sales[Revenue]`, `Sales[Orders]`, `Sales[Customers]`, `Sales[Average Order Value]`, `Returns[Return Rate]` |
| Monthly revenue | Line chart | X-axis `Date[Month]`; Y-axis `Sales[Revenue]`. If the axis shows a date hierarchy, click the arrow next to `Month` in the X-axis well and choose **Month** (not Date Hierarchy). |
| RFM segments | Matrix | Rows `Customer[RFM Segment]`; Values `Sales[Customers]`, `Sales[Revenue]`, `Sales[% of Customer Revenue]`. Visual filter: `RFM Segment` is not blank. Sort by `Revenue`, descending. |

**Page 2 – Customer retention**

| Visual | Type | Fields |
|---|---|---|
| Title | Text box | "Customer retention by monthly cohort" |
| Cohort heatmap | Matrix | Rows `Customer[Cohort Month]`; Columns `Sales[Months Since First Purchase]`; Values `Sales[Retention %]`. Visual filter: `Months Since First Purchase` 0 to 12. |

Heatmap colours: select the matrix → **Format → Cell elements → Background color → fx** → Format style **Gradient**, based on `Retention %`, lowest value `#F4F9FF`, highest value `#1757AC`. Turn off **Row subtotals** and **Column subtotals**.

Optional: add a slicer on `Date[Year]` to page 1. The cohort measures ignore date filters on purpose (`Cohort Size` removes them), so keep slicers off page 2.

## 6. Save and take screenshots

1. **File → Save** (keeps the PBIP format; Desktop may add a few files such as `diagramLayout.json`, which are fine to commit; `.pbi/localSettings.json` and `.pbi/cache.abf` are already in `.gitignore`).
2. Save screenshots of both pages as `docs/screenshots/powerbi_overview.png` and `docs/screenshots/powerbi_retention.png`.
3. In `README.md`, replace the HTML comment under **Screenshots** with:
   `![Power BI overview](docs/screenshots/powerbi_overview.png)`
4. Commit: `git add -A && git commit -m "Add Power BI screenshots"`.

## DAX measures in the model

| Measure | Table | Definition |
|---|---|---|
| Revenue | Sales | `SUM ( Sales[Line Revenue] )` |
| Orders | Sales | `DISTINCTCOUNT ( Sales[Invoice No] )` |
| Customers | Sales | `DISTINCTCOUNTNOBLANK ( Sales[Customer Key] )` |
| Average Order Value | Sales | `DIVIDE ( [Revenue], [Orders] )` |
| Units Sold | Sales | `SUM ( Sales[Quantity] )` |
| Revenue Previous Month | Sales | `CALCULATE ( [Revenue], DATEADD ( 'Date'[Date], -1, MONTH ) )` |
| Revenue MoM % | Sales | `DIVIDE ( [Revenue] - [Revenue Previous Month], [Revenue Previous Month] )` (written with variables) |
| Cohort Size | Sales | `[Customers]` with all date filters removed, at `Months Since First Purchase = 0` |
| Retention % | Sales | `DIVIDE ( [Customers], [Cohort Size] )` |
| % of Customer Revenue | Sales | `[Revenue]` divided by revenue from all known customers |
| Returned Value | Returns | sum of `Return Value`, excluding order-entry corrections |
| Return Rate | Returns | `DIVIDE ( [Returned Value], [Revenue] )` |

The model discourages implicit measures, so numeric columns are hidden and summarise to nothing by default.
