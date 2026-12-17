"""Draw the README charts from the CSV files in results/.

Charts only read results/*.csv, so every figure on a chart comes from a SQL
query in sql/questions/. Run on its own with: python scripts/make_charts.py
"""

from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import LinearSegmentedColormap
from matplotlib.ticker import FuncFormatter
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RESULTS = ROOT / "results"
CHARTS = RESULTS / "charts"

# Palette: validated categorical slots 1-2, one-hue blue ramp for magnitude.
BLUE, ORANGE = "#257de0", "#f47230"
TEXT, TEXT_2, GRID = "#191919", "#666666", "#e6e6e6"
BLUES = LinearSegmentedColormap.from_list(
    "blues", ["#f4f9ff", "#cce3fd", "#9dc8f7", "#6aabf1", "#338ced", "#2370cd", "#1757ac", "#0e3d7e"]
)

plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "font.size": 10,
    "text.color": TEXT,
    "axes.labelcolor": TEXT_2,
    "axes.edgecolor": GRID,
    "axes.titlesize": 13,
    "axes.titleweight": "bold",
    "axes.titlelocation": "left",
    "axes.titlepad": 24,
    "xtick.color": TEXT_2,
    "ytick.color": TEXT_2,
    "axes.spines.top": False,
    "axes.spines.right": False,
    "figure.dpi": 110,
    "axes.axisbelow": True,
    "savefig.dpi": 150,
    "savefig.bbox": "tight",
})

gbp_k = FuncFormatter(lambda v, _: f"£{v / 1000:,.0f}k")
gbp_m = FuncFormatter(lambda v, _: f"£{v / 1e6:,.1f}m")


def read(name: str) -> pd.DataFrame:
    return pd.read_csv(RESULTS / f"{name}.csv")


def subtitle(ax, text: str) -> None:
    ax.text(0, 1.01, text, transform=ax.transAxes, color=TEXT_2, fontsize=9.5, va="bottom")


def save(fig, name: str) -> None:
    fig.savefig(CHARTS / f"{name}.png", facecolor="white")
    plt.close(fig)
    print(f"   -> results/charts/{name}.png")


def monthly_revenue() -> None:
    df = read("01_monthly_revenue")
    df = df[~df["is_part_month"]].copy()
    df["date"] = pd.to_datetime(df["month"])
    # Trading year runs December to November; align both years on one axis.
    df["trading_year"] = df["date"].apply(lambda d: d.year + (1 if d.month == 12 else 0))
    df["pos"] = df["date"].dt.month % 12  # Dec = 0 ... Nov = 11
    labels = ["Dec", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov"]

    fig, ax = plt.subplots(figsize=(9, 4.6))
    for year, colour, name in [(2010, ORANGE, "Dec 2009 – Nov 2010"), (2011, BLUE, "Dec 2010 – Nov 2011")]:
        d = df[df["trading_year"] == year]
        ax.plot(d["pos"], d["revenue"], color=colour, lw=2, marker="o", ms=4, label=name)
    # Both lines end at almost the same point, so a legend is clearer than end labels.
    ax.legend(frameon=False, loc="upper left")
    ax.set_xticks(range(12), labels)
    ax.set_xlim(-0.3, 11.3)
    ax.yaxis.set_major_formatter(gbp_k)
    ax.set_ylim(0, None)
    ax.grid(axis="y", color=GRID, lw=0.8)
    ax.set_title("Monthly revenue: a strong autumn peak in both years")
    subtitle(ax, "Merchandise revenue by month, trading years December to November (Dec 2011 part month excluded)")
    save(fig, "01_monthly_revenue")


def pareto() -> None:
    df = read("02d_pareto_curve")
    summary = read("02c_pareto_summary").iloc[0]
    fig, ax = plt.subplots(figsize=(7, 4.6))
    ax.plot([0, *df["pct_of_products"]], [0, *df["cumulative_revenue_pct"]], color=BLUE, lw=2)
    share = summary["top_20pct_revenue_share_pct"]
    ax.plot([20, 20, 0], [0, share, share], color=TEXT_2, lw=1, ls="--")
    ax.scatter([20], [share], color=BLUE, s=40, zorder=3, edgecolor="white", linewidth=2)
    ax.annotate(f"Top 20% of products = {share:.1f}% of revenue", (20, share), xytext=(10, -22),
                textcoords="offset points", fontsize=9.5, color=TEXT)
    ax.set_xlim(0, 100)
    ax.set_ylim(0, 101)
    ax.set_xlabel("% of products (ranked by revenue)")
    ax.set_ylabel("Cumulative % of revenue")
    ax.grid(color=GRID, lw=0.8)
    ax.set_title("Pareto: a fifth of the range earns most of the revenue")
    subtitle(ax, f"{int(summary['products_sold']):,} products sold, Dec 2009 – Dec 2011")
    save(fig, "02_pareto_products")


def international_markets() -> None:
    df = read("03a_revenue_by_country")
    df = df[df["country"] != "United Kingdom"].head(10).iloc[::-1]
    uk = read("03b_uk_vs_international").set_index("market")
    fig, ax = plt.subplots(figsize=(8, 4.8))
    ax.barh(df["country"], df["revenue"], color=BLUE, height=0.7)
    for y, v in enumerate(df["revenue"]):
        ax.text(v, y, f"  £{v / 1000:,.0f}k", va="center", fontsize=9, color=TEXT)
    ax.xaxis.set_major_formatter(gbp_k)
    ax.set_xlim(0, df["revenue"].max() * 1.15)
    ax.grid(axis="x", color=GRID, lw=0.8)
    ax.tick_params(axis="y", length=0)
    intl = uk.loc["International"]
    ax.set_title("Top 10 international markets by revenue")
    subtitle(ax, f"International = {intl['pct_of_total_revenue']}% of revenue across "
                 f"{int(intl['countries'])} countries; the UK is the other "
                 f"{uk.loc['United Kingdom', 'pct_of_total_revenue']}%")
    save(fig, "03_international_markets")


def cohort_heatmap() -> None:
    df = read("05_cohort_retention")
    grid = df.pivot(index="cohort_month", columns="months_since_first", values="retention_pct")
    grid = grid.drop(columns=0).loc["2010-01":]  # month 0 is always 100%; Dec 2009 mixes in older customers
    grid = grid[[c for c in grid.columns if c <= 12]]
    fig, ax = plt.subplots(figsize=(9, 7.2))
    im = ax.imshow(grid.values, cmap=BLUES, vmin=0, vmax=40, aspect="auto")
    for i in range(grid.shape[0]):
        for j in range(grid.shape[1]):
            v = grid.values[i, j]
            if pd.notna(v):
                ax.text(j, i, f"{v:.0f}", ha="center", va="center", fontsize=7.5,
                        color="white" if v >= 25 else TEXT)
    ax.set_xticks(range(grid.shape[1]), grid.columns)
    ax.set_yticks(range(grid.shape[0]), grid.index)
    ax.set_xlabel("Months since first purchase")
    ax.set_ylabel("Cohort (month of first purchase)")
    for s in ax.spines.values():
        s.set_visible(False)
    ax.tick_params(length=0)
    cbar = fig.colorbar(im, ax=ax, shrink=0.6, pad=0.02)
    cbar.set_label("% of cohort buying in that month", color=TEXT_2)
    cbar.outline.set_visible(False)
    ax.set_title("Cohort retention: roughly one in five buy again in a later month")
    subtitle(ax, "% of each monthly cohort that purchased again, months 1–12 (Jan 2010 – Nov 2011 cohorts)")
    save(fig, "05_cohort_retention")


def rfm_segments() -> None:
    df = read("06_rfm_segments").iloc[::-1]
    fig, ax = plt.subplots(figsize=(8.5, 4.8))
    y = range(len(df))
    h = 0.36
    ax.barh([i + h / 2 + 0.01 for i in y], df["pct_of_customers"], height=h, color=ORANGE, label="% of customers")
    ax.barh([i - h / 2 - 0.01 for i in y], df["pct_of_revenue"], height=h, color=BLUE, label="% of revenue")
    for i, (c, r) in enumerate(zip(df["pct_of_customers"], df["pct_of_revenue"])):
        ax.text(c, i + h / 2, f" {c:.1f}%", va="center", fontsize=8.5, color=TEXT)
        ax.text(r, i - h / 2, f" {r:.1f}%", va="center", fontsize=8.5, color=TEXT)
    ax.set_yticks(list(y), df["segment"])
    ax.set_xlim(0, 80)
    ax.xaxis.set_major_formatter(FuncFormatter(lambda v, _: f"{v:.0f}%"))
    ax.grid(axis="x", color=GRID, lw=0.8)
    ax.tick_params(axis="y", length=0)
    ax.legend(frameon=False, loc="lower right")
    ax.set_title("RFM segments: share of customers vs share of revenue")
    subtitle(ax, "Customers with a Customer ID, scored on recency, frequency and spend (NTILE 1–5)")
    save(fig, "06_rfm_segments")


def day_hour_heatmap() -> None:
    df = read("09c_orders_day_by_hour")
    days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    grid = (df.pivot(index="day_of_week", columns="hour", values="orders")
              .reindex(days).fillna(0).astype(int))
    fig, ax = plt.subplots(figsize=(9, 3.8))
    im = ax.imshow(grid.values, cmap=BLUES, aspect="auto")
    vmax = grid.values.max()
    for i in range(grid.shape[0]):
        for j in range(grid.shape[1]):
            v = grid.values[i, j]
            if v:
                ax.text(j, i, f"{v:,}", ha="center", va="center", fontsize=7,
                        color="white" if v > vmax * 0.55 else TEXT)
    ax.set_xticks(range(grid.shape[1]), [f"{h:02d}:00" for h in grid.columns], rotation=45, ha="right")
    ax.set_yticks(range(7), days)
    for s in ax.spines.values():
        s.set_visible(False)
    ax.tick_params(length=0)
    cbar = fig.colorbar(im, ax=ax, shrink=0.8, pad=0.02)
    cbar.set_label("Orders", color=TEXT_2)
    cbar.outline.set_visible(False)
    ax.set_title("When orders are placed: weekday daytime, peaking around midday")
    subtitle(ax, "Number of orders by day of week and hour, Dec 2009 – Dec 2011 (almost no Saturday trading)")
    save(fig, "09_orders_day_hour")


def main() -> None:
    CHARTS.mkdir(parents=True, exist_ok=True)
    monthly_revenue()
    pareto()
    international_markets()
    cohort_heatmap()
    rfm_segments()
    day_hour_heatmap()


if __name__ == "__main__":
    main()
