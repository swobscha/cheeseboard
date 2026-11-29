"""Extract PyPI releases that declare a tracked tool as a core dependency, from BigQuery
`bigquery-public-data.pypi.distribution_metadata`.

One row per package release: package, version, uploaded_at, tracked_deps (sorted list of tracked pypi names that are
required without an `extra ==` marker). Releases with no tracked dependency are skipped. Tracked names come from
dbt/seeds/tool_packages.csv.

Usage: python extract/pypi_releases.py --week 2026-W46
       python extract/pypi_releases.py --weeks 104            (backfill)
       python extract/pypi_releases.py --weeks 104 --dry-run  (only print the bytes the query would scan)
Auth: GOOGLE_APPLICATION_CREDENTIALS, or gcp-key.json in the repo root.
Every BigQuery query (here and in find_candidates.py) goes through run_query: a dry run first, the 20 GB
maximum_bytes_billed cap, and a line with the bytes billed appended to docs/costs.md.
"""
import argparse
import csv
import datetime as dt
import json
import os

import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq
from google.cloud import bigquery

from github_common import ROOT, iso_week, weeks_arg

PACKAGES_CSV = ROOT / "dbt" / "seeds" / "tool_packages.csv"
OUT_DIR = ROOT / "data" / "raw" / "pypi_releases"
MAX_BYTES = 20 * 10**9

SQL = r"""
WITH releases AS (
  SELECT
    LOWER(REGEXP_REPLACE(name, r'[-_.]+', '-')) AS package,
    version,
    MIN(upload_time) AS uploaded_at,
    -- One file's requirements per release, preferring a wheel.
    ARRAY_AGG(STRUCT(requires_dist) ORDER BY packagetype = 'bdist_wheel' DESC, upload_time LIMIT 1)[OFFSET(0)].requires_dist
      AS requires_dist
  FROM `bigquery-public-data.pypi.distribution_metadata`
  WHERE upload_time >= @start AND upload_time < @end
  GROUP BY package, version
),
deps AS (
  SELECT package, version, uploaded_at,
    ARRAY(
      SELECT DISTINCT LOWER(REGEXP_REPLACE(REGEXP_EXTRACT(d, r'^\s*([A-Za-z0-9][A-Za-z0-9._-]*)'), r'[-_.]+', '-'))
      FROM UNNEST(requires_dist) AS d
      WHERE NOT REGEXP_CONTAINS(d, r'extra\s*==')  -- core dependencies only, not optional extras
    ) AS dep_names
  FROM releases
)
SELECT package, version, uploaded_at,
  ARRAY(SELECT x FROM UNNEST(dep_names) AS x WHERE x IN UNNEST(@tracked) ORDER BY x) AS tracked_deps
FROM deps
WHERE EXISTS (SELECT 1 FROM UNNEST(dep_names) AS x WHERE x IN UNNEST(@tracked))
"""


def client():
    key = os.environ.get("GOOGLE_APPLICATION_CREDENTIALS") or str(ROOT / "gcp-key.json")
    with open(key, encoding="utf-8-sig") as f:  # utf-8-sig: tolerate a byte-order mark (e.g. a key saved on Windows)
        return bigquery.Client.from_service_account_info(json.load(f))


def tracked_names():
    with open(PACKAGES_CSV, newline="", encoding="utf-8") as f:
        return [row["pypi_name"] for row in csv.DictReader(f)]


def run_query(bq, sql, params, label, dry_run_only=False):
    """Dry-run, stop above MAX_BYTES, run with maximum_bytes_billed, and log the bytes billed to docs/costs.md."""
    dry = bq.query(sql, job_config=bigquery.QueryJobConfig(dry_run=True, use_query_cache=False, query_parameters=params))
    print(f"{label}: dry run {dry.total_bytes_processed / 1e9:.3f} GB", flush=True)
    if dry.total_bytes_processed > MAX_BYTES:
        raise SystemExit(f"{label}: would scan more than {MAX_BYTES / 1e9:.0f} GB, stopping")
    if dry_run_only:
        return None
    job = bq.query(sql, job_config=bigquery.QueryJobConfig(maximum_bytes_billed=MAX_BYTES, query_parameters=params))
    table = job.result().to_arrow()
    billed = (job.total_bytes_billed or 0) / 1e9
    with open(ROOT / "docs" / "costs.md", "a", encoding="utf-8") as f:
        f.write(f"| {dt.date.today()} | {label} | {billed:.3f} GB |\n")
    print(f"{label}: {table.num_rows} rows, billed {billed:.3f} GB", flush=True)
    return table


def releases(bq, start, end, label, dry_run_only=False):
    params = [bigquery.ArrayQueryParameter("tracked", "STRING", tracked_names()),
              bigquery.ScalarQueryParameter("start", "TIMESTAMP", dt.datetime.combine(start, dt.time(), dt.timezone.utc)),
              bigquery.ScalarQueryParameter("end", "TIMESTAMP", dt.datetime.combine(end, dt.time(), dt.timezone.utc))]
    return run_query(bq, SQL, params, f"`distribution_metadata` releases with tracked deps, {label}", dry_run_only)


def write(table, name):
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    pq.write_table(table, OUT_DIR / f"{name}.parquet")


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--week", help="ISO week, e.g. 2026-W46")
    p.add_argument("--weeks", type=int, default=1, help="backfill the last N complete weeks")
    p.add_argument("--dry-run", action="store_true", help="only print the bytes the query would scan")
    args = p.parse_args()
    weeks = weeks_arg(args)
    year, wk = weeks[0].split("-W")
    start = dt.date.fromisocalendar(int(year), int(wk), 1)
    year, wk = weeks[-1].split("-W")
    end = dt.date.fromisocalendar(int(year), int(wk), 7) + dt.timedelta(days=1)  # exclusive

    table = releases(client(), start, end, f"{weeks[0]} to {weeks[-1]}", args.dry_run)
    if table is None:
        raise SystemExit(0)
    table = table.append_column("week", pa.array([iso_week(t.date()) for t in table["uploaded_at"].to_pylist()], pa.string()))
    for w in weeks:
        write(table.filter(pc.equal(table["week"], w)), w)
    print(f"wrote {len(weeks)} weekly files to {OUT_DIR.relative_to(ROOT)}")
