Data files are not stored in git.

- `raw/` - the UCI download, created by `python scripts/download_data.py`
- `retail.duckdb` - the DuckDB database, rebuilt by `python scripts/run_analysis.py`
- `model/` - Parquet copies of the star-schema tables for Power BI, rebuilt by `run_analysis.py`
