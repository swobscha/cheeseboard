"""Backfill ClickPy downloads for N complete ISO weeks: each query covers 8 weeks x one chunk of packages.

Usage: python extract/backfill_clickpy.py --weeks 104 --until 2026-W47 [--skip-existing]
Resume-safe: each query's result is saved to data/raw/_partial/clickpy/{first week}_{last week}/{chunk}.parquet as
soon as it arrives, and a rerun with the same arguments skips the parts already saved. A week's file in
data/raw/clickpy/ is only written once every package chunk of its 8 weeks is in. Pass --until so a restart after a
new week completes keeps the same 8-week groups, and don't change tool_packages.csv mid-backfill.
Quota: about 7 rows per package per week against the public server's 60,000 rows an hour (about 6 h for 500
packages over 104 weeks); the extract sleeps through quota limits by itself.
"""
import argparse
import datetime as dt
import shutil

import pyarrow as pa
import pyarrow.parquet as pq

from clickpy import (CHUNK, OUT_DIR, ROOT, check_complete, client, iso_week, latest_complete_date, query,
                     tool_names, week_bounds, write_weeks)

WEEKS_PER_QUERY = 8
PARTIAL = ROOT / "data" / "raw" / "_partial" / "clickpy"


def save(table, path):
    """Write via a temp file and rename, so a killed run never leaves half a file behind."""
    tmp = path.with_suffix(".tmp")
    pq.write_table(table, tmp)
    tmp.replace(path)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--weeks", type=int, default=104)
    p.add_argument("--until", help="last ISO week to include (default: the latest complete week)")
    p.add_argument("--skip-existing", action="store_true")
    args = p.parse_args()

    ch = client()
    if args.until:
        last_sunday = week_bounds(args.until)[1]
    else:
        latest = latest_complete_date(ch)
        last_sunday = latest - dt.timedelta(days=(latest.isoweekday() % 7))
    weeks = [iso_week(last_sunday - dt.timedelta(weeks=i)) for i in range(args.weeks)][::-1]
    check_complete(weeks, ch)
    if args.skip_existing:
        weeks = [w for w in weeks if not (OUT_DIR / f"{w}.parquet").exists()]
    names = tool_names()
    chunks = [names[i:i + CHUNK] for i in range(0, len(names), CHUNK)]
    print(f"Backfilling {len(weeks)} weeks ({weeks[0] if weeks else '-'} to {weeks[-1] if weeks else '-'}) for "
          f"{len(names)} packages: {len(chunks)} package chunks per {WEEKS_PER_QUERY} weeks", flush=True)

    for i in range(0, len(weeks), WEEKS_PER_QUERY):
        run_weeks = weeks[i:i + WEEKS_PER_QUERY]
        part_dir = PARTIAL / f"{run_weeks[0]}_{run_weeks[-1]}"
        part_dir.mkdir(parents=True, exist_ok=True)
        for j, chunk in enumerate(chunks):
            path = part_dir / f"{j:03d}.parquet"
            if not path.exists():
                save(query(run_weeks, chunk, ch), path)
                print(f"  {run_weeks[0]}..{run_weeks[-1]}: chunk {j + 1}/{len(chunks)} saved", flush=True)
        table = pa.concat_tables([pq.read_table(part_dir / f"{j:03d}.parquet") for j in range(len(chunks))])
        write_weeks(table, run_weeks, len(names))
        shutil.rmtree(part_dir)
