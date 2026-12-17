"""Download the UCI Online Retail II dataset and save it as one CSV.

Source: Chen, D. (2012). Online Retail II [Dataset]. UCI Machine Learning Repository.
https://doi.org/10.24432/C5CG6D  -  licence: CC BY 4.0

The UCI zip holds one Excel workbook with two sheets (2009-2010 and 2010-2011).
Both sheets are stacked into data/raw/online_retail_ii.csv so DuckDB can read it.
Reading the workbook takes a few minutes; it only needs to happen once.
"""

from pathlib import Path
import sys
import urllib.request
import zipfile

import pandas as pd

try:
    # Verify HTTPS against the operating system's certificate store, which builds
    # the UCI site's certificate chain more reliably than Python's bundled store.
    import truststore

    truststore.inject_into_ssl()
except ImportError:
    pass

URL = "https://archive.ics.uci.edu/static/public/502/online+retail+ii.zip"
ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
ZIP_PATH = RAW / "online_retail_ii.zip"
CSV_PATH = RAW / "online_retail_ii.csv"


def main() -> None:
    RAW.mkdir(parents=True, exist_ok=True)

    if CSV_PATH.exists():
        print(f"Already present: {CSV_PATH.relative_to(ROOT)}")
        return

    if not ZIP_PATH.exists():
        print(f"Downloading {URL}")
        try:
            urllib.request.urlretrieve(URL, ZIP_PATH)
        except Exception as exc:  # noqa: BLE001
            sys.exit(f"Download failed: {exc}\nDownload the file manually from "
                     f"https://archive.ics.uci.edu/dataset/502/online+retail+ii "
                     f"and save it as {ZIP_PATH}")

    with zipfile.ZipFile(ZIP_PATH) as zf:
        xlsx_name = next(n for n in zf.namelist() if n.lower().endswith(".xlsx"))
        zf.extract(xlsx_name, RAW)
    xlsx_path = RAW / xlsx_name

    print(f"Reading {xlsx_name} (both sheets) - this takes a few minutes...")
    sheets = pd.read_excel(
        xlsx_path,
        sheet_name=None,
        dtype={"Invoice": str, "StockCode": str, "Description": str, "Country": str},
    )
    frames = []
    for name, df in sheets.items():
        df["source_sheet"] = name
        frames.append(df)
        print(f"  sheet {name}: {len(df):,} rows")
    combined = pd.concat(frames, ignore_index=True)
    combined.to_csv(CSV_PATH, index=False, date_format="%Y-%m-%d %H:%M:%S")
    xlsx_path.unlink()
    print(f"Saved {len(combined):,} rows to {CSV_PATH.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
