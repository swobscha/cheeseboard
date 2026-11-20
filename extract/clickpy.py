"""Extract PyPI downloads for the tracked tools from ClickPy (ClickHouse public server).

Grain: one row per date x project. Installers and Canada are pivoted into columns on the server, because the
public `demo` user may only fetch 60,000 result rows and run 60 queries per hour.

Usage: python extract/clickpy.py --week 2026-W46
Writes data/raw/clickpy/{week}.parquet
"""
import argparse
import csv
import datetime as dt
import re
import time
from pathlib import Path

import clickhouse_connect
import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq

ROOT = Path(__file__).resolve().parent.parent
TOOLS_CSV = ROOT / "dbt" / "seeds" / "tools.csv"
OUT_DIR = ROOT / "data" / "raw" / "clickpy"
MIRRORS = ["bandersnatch", "Nexus", "Artifactory", "devpi", "z3c.pypimirror", "pep381client"]
MAX_DIFF = 0.005  # pivoted total may differ from ClickPy's plain daily total by at most 0.5% per project-week
# The public server silently stops reading past 1B rows by default; make it fail instead.
SETTINGS = {"max_result_rows": 0, "read_overflow_mode": "throw"}

SQL = """
SELECT d.date AS date, d.project AS project,
       d.downloads, d.pip, d.uv, d.poetry, d.mirror, d.other,
       d.ca_downloads, d.ca_mirror, t.check_total
FROM (
    SELECT date, project,
           sum(count) AS downloads,
           sumIf(count, installer = 'pip') AS pip,
           sumIf(count, installer = 'uv') AS uv,
           sumIf(count, installer = 'poetry') AS poetry,
           sumIf(count, installer IN %(mirrors)s) AS mirror,
           downloads - pip - uv - poetry - mirror AS other,
           sumIf(count, country_code = 'CA') AS ca_downloads,
           sumIf(count, country_code = 'CA' AND installer IN %(mirrors)s) AS ca_mirror
    FROM pypi.pypi_downloads_per_day_by_version_by_installer_by_type_by_country
    WHERE project IN %(names)s AND date BETWEEN %(start)s AND %(end)s
    GROUP BY date, project
) AS d
LEFT JOIN (
    SELECT date, project, sum(count) AS check_total
    FROM pypi.pypi_downloads_per_day
    WHERE project IN %(names)s AND date BETWEEN %(start)s AND %(end)s
    GROUP BY date, project
) AS t ON d.date = t.date AND d.project = t.project
"""


def client():
    return run(
        clickhouse_connect.get_client,
        host="sql-clickhouse.clickhouse.com", port=443, username="demo", password="",
        secure=True, compress=True, settings=SETTINGS,
    )


def week_bounds(week):
    year, wk = week.split("-W")
    start = dt.date.fromisocalendar(int(year), int(wk), 1)
    return start, start + dt.timedelta(days=6)


def iso_week(day):
    y, w, _ = day.isocalendar()
    return f"{y}-W{w:02d}"


def tool_names():
    with open(TOOLS_CSV, newline="", encoding="utf-8") as f:
        return [row["pypi_name"] for row in csv.DictReader(f)]


def run(fn, *args, **kwargs):
    """Call the server; on an hourly-quota error, sleep until the quota window ends and retry."""
    for attempt in range(6):
        try:
            return fn(*args, **kwargs)
        except Exception as e:
            msg = str(e)
            m = re.search(r"Interval will end at (\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)", msg)
            if "QUOTA_EXCEEDED" in msg and m:
                end = dt.datetime.fromisoformat(m.group(1)).replace(tzinfo=dt.timezone.utc)
                wait = max(60, (end - dt.datetime.now(dt.timezone.utc)).total_seconds() + 60)
                print(f"  quota reached, sleeping {wait / 60:.0f} min", flush=True)
                time.sleep(wait)
            elif attempt < 5:
                time.sleep(10 * (attempt + 1))
            else:
                raise


def latest_complete_date(ch):
    return dt.date.fromisoformat(str(run(ch.command, "SELECT max(date) FROM pypi.pypi_downloads_per_day WHERE project = 'requests'")))


def extract_weeks(weeks, ch=None):
    """Extract a run of consecutive ISO weeks in one query; write one Parquet file per week."""
    ch = ch or client()
    start, end = week_bounds(weeks[0])[0], week_bounds(weeks[-1])[1]
    latest = latest_complete_date(ch)
    if end > latest:
        raise SystemExit(f"{weeks[-1]} ends {end}, but ClickPy data is only complete to {latest}")

    names = tool_names()
    params = {"names": names, "mirrors": MIRRORS, "start": start, "end": end}
    table = run(ch.query_arrow, SQL, parameters=params)
    # ClickHouse Date arrives as days since 1970-01-01 (uint16); make it a real date.
    i = table.schema.get_field_index("date")
    table = table.set_column(i, "date", table["date"].cast(pa.int32()).cast(pa.date32()))

    # The pivoted total must match ClickPy's plain daily total for each project-week.
    week_col = pa.array([iso_week(d) for d in table["date"].to_pylist()])
    table = table.append_column("week", week_col)
    sums = table.group_by(["week", "project"]).aggregate([("downloads", "sum"), ("check_total", "sum")])
    for w, p, got, want in zip(*(sums[c].to_pylist() for c in ["week", "project", "downloads_sum", "check_total_sum"])):
        if want and abs(got - want) / want > MAX_DIFF:
            raise SystemExit(f"{w} {p}: pivoted {got} vs daily total {want}, differs by more than {MAX_DIFF:.1%}")

    cols = ["week", "date", "project", "downloads", "pip", "uv", "poetry", "mirror", "other", "ca_downloads", "ca_mirror"]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for w in weeks:
        part = table.filter(pc.equal(table["week"], w)).select(cols)
        pq.write_table(part, OUT_DIR / f"{w}.parquet")
        total = pc.sum(part["downloads"]).as_py() or 0
        print(f"{w}: {part.num_rows} rows, {total:,} downloads, "
              f"{len(set(part['project'].to_pylist()))}/{len(names)} tools", flush=True)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--week", required=True, help="ISO week, e.g. 2026-W46")
    extract_weeks([p.parse_args().week])
