"""Run every SQL file in order against a local DuckDB database and export results.

    python scripts/run_analysis.py

1. sql/01_data_preparation.sql   - cleaning, with a before/after row-count table
2. sql/02_star_schema.sql        - fact and dimension tables
3. sql/03_kpi_summary.sql        - headline figures (match the Power BI cards)
4. sql/questions/*.sql           - the ten business questions

A statement preceded by a line "-- @output: <name>" is exported to
results/<name>.csv. The star-schema tables are also written to data/model/ as
Parquet files for the Power BI report. Charts are drawn at the end.
"""

from pathlib import Path
import os
import re
import sys
import time

import duckdb

ROOT = Path(__file__).resolve().parents[1]
DB_PATH = ROOT / "data" / "retail.duckdb"
RESULTS = ROOT / "results"
MODEL_DIR = ROOT / "data" / "model"
RAW_CSV = ROOT / "data" / "raw" / "online_retail_ii.csv"

SQL_FILES = [
    ROOT / "sql" / "01_data_preparation.sql",
    ROOT / "sql" / "02_star_schema.sql",
    ROOT / "sql" / "03_kpi_summary.sql",
    *sorted((ROOT / "sql" / "questions").glob("*.sql")),
]

# Tables exported for Power BI. dim_customer gains the RFM scores and segment
# from sql/questions/06_rfm_segmentation.sql so the report has one customer table.
MODEL_EXPORTS = {
    "fact_sales": "SELECT * FROM fact_sales",
    "fact_returns": "SELECT * FROM fact_returns",
    "dim_date": "SELECT * FROM dim_date",
    "dim_product": "SELECT * FROM dim_product",
    "dim_country": "SELECT * FROM dim_country",
    "dim_customer": """
        SELECT c.*, r.recency_days, r.frequency, r.monetary,
               r.r_score, r.f_score, r.m_score, r.fm_score, r.segment AS rfm_segment
        FROM dim_customer AS c
        LEFT JOIN customer_rfm AS r USING (customer_key)
    """,
}

OUTPUT_MARKER = re.compile(r"^\s*--\s*@output:\s*(\S+)", re.MULTILINE)


def split_statements(sql_text: str) -> list[str]:
    """Split a script on semicolons that end a line (the house style here)."""
    parts = re.split(r";[ \t]*(?:\r?\n|$)", sql_text)
    return [p for p in parts if re.sub(r"--[^\n]*|/\*.*?\*/", "", p, flags=re.S).strip()]


def run_file(con: duckdb.DuckDBPyConnection, path: Path) -> None:
    print(f"\n== {path.relative_to(ROOT).as_posix()}")
    for statement in split_statements(path.read_text(encoding="utf-8")):
        marker = OUTPUT_MARKER.search(statement)
        if marker:
            name = marker.group(1)
            rel = con.sql(statement)
            df = rel.df()
            # SUM() of integers returns HUGEINT, which pandas reads as float.
            for col, col_type in zip(rel.columns, rel.types):
                if str(col_type) == "HUGEINT":
                    df[col] = df[col].astype("Int64")
            df.to_csv(RESULTS / f"{name}.csv", index=False)
            print(f"   -> results/{name}.csv ({len(df):,} rows)")
            if name.startswith("00_"):
                print(df.to_string(index=False))
        else:
            con.execute(statement)


def main() -> None:
    os.chdir(ROOT)  # SQL files use paths relative to the repo root
    if not RAW_CSV.exists():
        sys.exit("Raw data not found. Run: python scripts/download_data.py")

    RESULTS.mkdir(exist_ok=True)
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    if DB_PATH.exists():
        DB_PATH.unlink()

    start = time.perf_counter()
    con = duckdb.connect(str(DB_PATH))
    for path in SQL_FILES:
        run_file(con, path)

    print("\n== Exporting star-schema tables for Power BI (data/model/*.parquet)")
    for table, query in MODEL_EXPORTS.items():
        target = (MODEL_DIR / f"{table}.parquet").as_posix()
        con.execute(f"COPY ({query}) TO '{target}' (FORMAT parquet)")
        print(f"   -> data/model/{table}.parquet")
    con.close()

    print("\n== Drawing charts")
    sys.path.insert(0, str(ROOT / "scripts"))
    import make_charts
    make_charts.main()

    print(f"\nDone in {time.perf_counter() - start:.0f} seconds.")


if __name__ == "__main__":
    main()
