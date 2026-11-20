"""Extract new GitHub stars per repo per day from GET /repos/{repo}/stargazers/history.

The endpoint returns Sunday-start weeks, newest first, 30 per page, each with a `days` array (Sunday to Saturday).
It only counts stars that still exist (GitHub keeps no record of unstars).

Usage: python extract/github_stars.py --week 2026-W46      (one week)
       python extract/github_stars.py --weeks 104          (backfill: last 104 complete weeks)
Writes data/raw/github_stars/{week}.parquet with week, date, repo, stars.
"""
import argparse
import datetime as dt

import pyarrow as pa

import github_common as gh

SCHEMA = pa.schema([("week", pa.string()), ("date", pa.date32()), ("repo", pa.string()), ("stars", pa.int64())])


def star_days(repo, start, end):
    """Daily new-star counts for one repo between start and end (inclusive)."""
    out, url = [], f"{gh.API}/repos/{repo}/stargazers/history"
    while url:
        page, url = gh.get(url)
        for wk in page:
            sunday = dt.datetime.fromtimestamp(wk["week"], dt.timezone.utc).date()
            for i, n in enumerate(wk["days"]):
                day = sunday + dt.timedelta(days=i)
                if start <= day <= end:
                    out.append({"week": gh.iso_week(day), "date": day, "repo": repo, "stars": n})
        # Pages go back in time; stop once a page reaches the week that contains `start`.
        if not page or dt.datetime.fromtimestamp(page[-1]["week"], dt.timezone.utc).date() <= start:
            break
    return out


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--week", help="ISO week, e.g. 2026-W46")
    p.add_argument("--weeks", type=int, default=1, help="backfill the last N complete weeks")
    weeks = gh.weeks_arg(p.parse_args())
    start, end = gh.week_bounds(weeks[0])[0], gh.week_bounds(weeks[-1])[1]
    rows = []
    for repo in gh.repos():
        rows += star_days(repo, start, end)
    gh.write_weeks("github_stars", rows, SCHEMA, weeks)
    print(f"API calls: {gh.calls}")
