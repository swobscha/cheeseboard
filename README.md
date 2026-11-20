# Dev Tool Tracker

A dashboard of adoption trends for 150 Python developer tools across 10 categories, refreshed every week. It is
built from PyPI download logs, GitHub activity and PyPI package metadata. It answers questions such as which tools
are gaining share, whether GitHub stars predict downloads, and which tools packages are switching between.

![Categories page](docs/img/categories.png)

**Live site:** not public yet. The repository is private until the dashboard is final. Then it will be published at
`data.samwobschall.dev` (see the go-live steps in `docs/decisions.md`).

**Latest findings:** [`docs/report-2026-11.md`](docs/report-2026-11.md)

## How it works

```
ClickPy (PyPI downloads) ──┐
GitHub REST API ───────────┼─> extract/*.py ─> data/raw/*.parquet ─> dbt + DuckDB ─> data/marts/*.parquet ─> Evidence site
BigQuery (PyPI metadata) ──┘
```

- **Extract:** small Python scripts, one per source, one ISO week at a time.
- **Transform:** dbt-duckdb models, incremental by week, with tests on every model.
- **Dashboard:** Evidence, open-source edition, in `site/`.
- **Schedule:** a GitHub Actions workflow runs every Monday at 09:00 UTC.

Metric definitions are in [`docs/metrics.md`](docs/metrics.md), design decisions in
[`docs/decisions.md`](docs/decisions.md), and usage and cost in [`docs/costs.md`](docs/costs.md).

## Run it locally

You need Python 3.12 and Node 22. Sign in to the GitHub CLI (`gh auth login`). For the package-metadata extract you
also need a BigQuery sandbox service-account key saved as `gcp-key.json` (git-ignored).

```bash
python -m venv .venv
.venv\Scripts\activate            # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt

# extract one week (or backfill: see the scripts' --weeks option)
python extract/clickpy.py --week 2026-W46
python extract/github_stars.py --week 2026-W46
python extract/github_activity.py --week 2026-W46
python extract/pypi_releases.py --week 2026-W46

dbt build --project-dir dbt       # models + tests; exports marts to data/marts/

cd site
npm ci
npm run sources
npm run build
npx serve build                   # http://localhost:3000
```

## Scale and cost

All numbers were measured on the 2026-W46 refresh.

| | Value |
|---|---|
| Tools, weeks | 150 tools, 104 weeks (2024-W47 to 2026-W46) |
| Rows covered | 109,178 tool-days of downloads (306.6 billion reported downloads), 108,964 repo-days of stars, 283,862 commits, 7,665 releases, 3.8 million PyPI releases analysed for switching |
| Data per weekly run | ClickPy: 2 queries, 1,050 rows. GitHub API: 505 calls. BigQuery: 0.17 GB |
| Extract time per weekly run | ClickPy 5 s, GitHub stars ~20 s, commits and releases ~6 min, BigQuery 10 s |
| dbt, weekly run (adds one week) | 20.3 s of dbt time (42 s wall clock), 90 nodes (1 seed, 15 models, 74 tests) |
| dbt, full rebuild (104 weeks) | 35.7 s of dbt time (64 s wall clock) |
| GitHub Actions, weekly workflow | 6 min 29 s end to end (measured without the BigQuery step, which takes ~10 s locally). Artifacts: warehouse 92.5 MB, site 28 MB |
| One-time backfill | ClickPy 119 min (hourly quota), GitHub 3,954 API calls, BigQuery 6.1 GB |
| Cost | $0: ClickPy public server, GitHub API, BigQuery sandbox (148 GB of the free 1 TB used in Nov 2026, mostly one-off validation) |

## Caveats

- **Downloads aren't users.** CI pipelines reinstall packages constantly.
- **PyPI's counting change.** On 24 Aug 2026 PyPI stopped counting `.metadata` requests. Earlier downloads are
  adjusted, with a typical error of 7–13% per tool in two spot checks. Installer splits before that date aren't
  reliable.
- **Stars.** GitHub only exposes stars that still exist, so past weeks can shrink slightly.
- **Switching counts packages, not users.**
- **Canada is a small, CI-heavy slice** (under 1% of downloads).

Details and the validation numbers are on the site's Methodology page.
