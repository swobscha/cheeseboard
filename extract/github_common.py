"""Shared helpers for the GitHub REST API extracts: auth, rate limits, paging, ISO weeks."""
import csv
import datetime as dt
import http.client
import json
import os
import re
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq

ROOT = Path(__file__).resolve().parent.parent
TOOLS_CSV = ROOT / "dbt" / "seeds" / "tools.csv"
API = "https://api.github.com"
calls = 0  # API calls made by this process


def token():
    tok = os.environ.get("GITHUB_TOKEN")
    if not tok:
        tok = subprocess.run(["gh", "auth", "token"], capture_output=True, text=True, check=True).stdout.strip()
    return tok


HEADERS = {"Authorization": f"Bearer {token()}", "Accept": "application/vnd.github+json",
           "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "dev-tool-tracker"}


def get(url):
    """GET one page. Returns (json, next_url). Sleeps through rate limits, retries 5xx, fails on 404."""
    global calls
    for attempt in range(6):
        req = urllib.request.Request(url, headers=HEADERS)
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                calls += 1
                body = json.loads(resp.read())
                remaining = int(resp.headers.get("X-RateLimit-Remaining", "1000"))
                if remaining < 50:
                    wait = int(resp.headers["X-RateLimit-Reset"]) - time.time() + 5
                    print(f"  rate limit low ({remaining} left), sleeping {wait / 60:.0f} min", flush=True)
                    time.sleep(max(wait, 0))
                m = re.search(r'<([^>]+)>;\s*rel="next"', resp.headers.get("Link", ""))
                return body, (m.group(1) if m else None)
        except urllib.error.HTTPError as e:
            calls += 1
            if e.code == 404:
                raise SystemExit(f"404 Not Found: {url}")
            if e.code in (403, 429) and e.headers.get("X-RateLimit-Remaining") == "0":
                wait = int(e.headers["X-RateLimit-Reset"]) - time.time() + 5
                print(f"  rate limited, sleeping {wait / 60:.0f} min", flush=True)
                time.sleep(max(wait, 0))
            elif e.code >= 500 or e.code in (403, 429):
                time.sleep(10 * (attempt + 1))
            else:
                raise
        except (urllib.error.URLError, TimeoutError, http.client.HTTPException, ConnectionError):
            time.sleep(10 * (attempt + 1))  # dropped connection or timeout: wait and retry
    raise SystemExit(f"giving up after retries: {url}")


def repos():
    """Distinct GitHub repos of the tracked tools; tools without a repo are skipped."""
    with open(TOOLS_CSV, newline="", encoding="utf-8") as f:
        return sorted({row["github_repo"] for row in csv.DictReader(f) if row["github_repo"]})


def iso_week(day):
    y, w, _ = day.isocalendar()
    return f"{y}-W{w:02d}"


def week_bounds(week):
    year, wk = week.split("-W")
    start = dt.date.fromisocalendar(int(year), int(wk), 1)
    return start, start + dt.timedelta(days=6)


def last_complete_weeks(n):
    """The n most recent complete ISO weeks (Monday-Sunday), oldest first."""
    today = dt.datetime.now(dt.timezone.utc).date()
    last_sunday = today - dt.timedelta(days=(today.isoweekday() % 7) or 7)
    return [iso_week(last_sunday - dt.timedelta(weeks=i)) for i in range(n)][::-1]


def weeks_arg(args):
    """--week W gives [W]; --weeks N gives the last N complete weeks."""
    weeks = [args.week] if args.week else last_complete_weeks(args.weeks)
    today = dt.datetime.now(dt.timezone.utc).date()
    if week_bounds(weeks[-1])[1] >= today:
        raise SystemExit(f"{weeks[-1]} is not complete yet")
    return weeks


def write_weeks(source, rows, schema, weeks):
    """Write one Parquet file per ISO week (empty weeks too), from rows that carry a 'week' key."""
    out_dir = ROOT / "data" / "raw" / source
    out_dir.mkdir(parents=True, exist_ok=True)
    for w in weeks:
        part = [r for r in rows if r["week"] == w]
        pq.write_table(pa.Table.from_pylist(part, schema=schema), out_dir / f"{w}.parquet")
        print(f"{source} {w}: {len(part)} rows", flush=True)
