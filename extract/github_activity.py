"""Extract commits (default branch) and published releases per repo from the GitHub REST API.

Commit authors are the GitHub login, or a short hash of the commit email when there is no login.
Bot accounts (login or name ending in "[bot]") are left out.

Usage: python extract/github_activity.py --week 2026-W46      (one week)
       python extract/github_activity.py --weeks 104          (backfill: last 104 complete weeks)
       python extract/github_activity.py --weeks 104 --estimate   (only count the API calls a backfill would need)
Writes data/raw/github_commits/{week}.parquet and data/raw/github_releases/{week}.parquet.
"""
import argparse
import datetime as dt
import hashlib
import math
import re
import shutil

import pyarrow as pa
import pyarrow.parquet as pq

import github_common as gh

COMMITS = pa.schema([("week", pa.string()), ("repo", pa.string()), ("sha", pa.string()),
                     ("committed_at", pa.timestamp("s", tz="UTC")), ("author", pa.string())])
RELEASES = pa.schema([("week", pa.string()), ("repo", pa.string()), ("tag_name", pa.string()),
                      ("published_at", pa.timestamp("s", tz="UTC")), ("prerelease", pa.bool_())])


def ts(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))


def commits_url(repo, start, end, per_page):
    return (f"{gh.API}/repos/{repo}/commits?since={start}T00:00:00Z"
            f"&until={end + dt.timedelta(days=1)}T00:00:00Z&per_page={per_page}")


def commit_pages(repo, start, end):
    """API pages a commit backfill needs: ask for 1 per page and read the last page number."""
    page, _ = gh.get(commits_url(repo, start, end, 1))
    if not page:
        return 0
    # With per_page=1, the Link header's "last" page number is the commit count.
    m = re.search(r'[?&]page=(\d+)>;\s*rel="last"', gh.last_link)
    return math.ceil(int(m.group(1)) / 100) if m else 1


def commits(repo, start, end):
    out, url = [], commits_url(repo, start, end, 100)
    while url:
        page, url = gh.get(url)
        for c in page:
            login = (c.get("author") or {}).get("login")
            name = c["commit"]["author"].get("name") or ""
            if (login or "").endswith("[bot]") or name.endswith("[bot]"):
                continue
            author = login or "email:" + hashlib.sha1(c["commit"]["author"]["email"].lower().encode()).hexdigest()[:12]
            when = ts(c["commit"]["committer"]["date"])
            out.append({"week": gh.iso_week(when.date()), "repo": repo, "sha": c["sha"],
                        "committed_at": when, "author": author})
    return [r for r in out if start <= r["committed_at"].date() <= end]


def releases(repo, start, end):
    out, url = [], f"{gh.API}/repos/{repo}/releases?per_page=30"  # release notes make big pages
    while url:
        page, url = gh.get(url)
        for r in page:
            if r.get("draft") or not r.get("published_at"):
                continue
            when = ts(r["published_at"])
            if start <= when.date() <= end:
                out.append({"week": gh.iso_week(when.date()), "repo": repo, "tag_name": r["tag_name"],
                            "published_at": when, "prerelease": r["prerelease"]})
        # Releases come newest first (by creation); stop once a whole page is older than the range.
        if not page or all(ts(r["created_at"]).date() < start for r in page):
            break
    return out


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--week", help="ISO week, e.g. 2026-W46")
    p.add_argument("--weeks", type=int, default=1, help="backfill the last N complete weeks")
    p.add_argument("--estimate", action="store_true", help="only print the commit pages a backfill needs")
    args = p.parse_args()
    weeks = gh.weeks_arg(args)
    start, end = gh.week_bounds(weeks[0])[0], gh.week_bounds(weeks[-1])[1]

    if args.estimate:
        pages = {repo: commit_pages(repo, start, end) for repo in gh.repos()}
        for repo, n in sorted(pages.items(), key=lambda kv: -kv[1])[:10]:
            print(f"  {repo}: {n} pages")
        print(f"Commit pages for {start}..{end}: {sum(pages.values())}; estimate calls used: {gh.calls}")
        raise SystemExit(0)

    # Save each repo as it finishes, so a failed backfill resumes where it stopped.
    partial = gh.ROOT / "data" / "raw" / "_partial" / f"activity_{start}_{end}"
    partial.mkdir(parents=True, exist_ok=True)
    c_rows, r_rows = [], []
    for repo in gh.repos():
        c_file, r_file = partial / f"{repo.replace('/', '__')}.commits.parquet", partial / f"{repo.replace('/', '__')}.releases.parquet"
        if not (c_file.exists() and r_file.exists()):
            pq.write_table(pa.Table.from_pylist(commits(repo, start, end), schema=COMMITS), c_file)
            pq.write_table(pa.Table.from_pylist(releases(repo, start, end), schema=RELEASES), r_file)
        c_rows += pq.read_table(c_file).to_pylist()
        r_rows += pq.read_table(r_file).to_pylist()
    gh.write_weeks("github_commits", c_rows, COMMITS, weeks)
    gh.write_weeks("github_releases", r_rows, RELEASES, weeks)
    shutil.rmtree(partial)
    print(f"API calls: {gh.calls}")
