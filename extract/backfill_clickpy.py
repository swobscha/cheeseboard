"""Backfill ClickPy downloads for the last N complete ISO weeks, 8 weeks per query.

Usage: python extract/backfill_clickpy.py --weeks 104 [--skip-existing]
At about 1,050 rows per week, 104 weeks need about 2 hours of the public server's hourly row quota;
the extract sleeps through quota limits by itself.
"""
import argparse
import datetime as dt

from clickpy import OUT_DIR, client, extract_weeks, iso_week, latest_complete_date

CHUNK = 8

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--weeks", type=int, default=104)
    p.add_argument("--skip-existing", action="store_true")
    args = p.parse_args()

    ch = client()
    latest = latest_complete_date(ch)
    last_sunday = latest - dt.timedelta(days=(latest.isoweekday() % 7))
    weeks = [iso_week(last_sunday - dt.timedelta(weeks=i)) for i in range(args.weeks)][::-1]
    if args.skip_existing:
        weeks = [w for w in weeks if not (OUT_DIR / f"{w}.parquet").exists()]
    print(f"Backfilling {len(weeks)} weeks: {weeks[0] if weeks else '-'} to {weeks[-1] if weeks else '-'}", flush=True)

    # Group into runs of consecutive weeks so each query covers one date range.
    for i in range(0, len(weeks), CHUNK):
        extract_weeks(weeks[i:i + CHUNK], ch)
