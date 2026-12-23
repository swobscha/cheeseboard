# cheeseboard

A dashboard of adoption trends for 1,129 Python developer tools across 10 categories (58 subcategories), refreshed every week. It is
built from PyPI download logs, GitHub stars and PyPI package metadata. It answers questions such as which tools are
gaining share and which packages new projects depend on.

![A tour of the dashboard in dark mode: Overview, Market share, Regional comparison, Dependency share, Up and coming and a tool profile](docs/img/tour-dark.gif)

**Live site:** [cheeseboard.samwobschall.dev](https://cheeseboard.samwobschall.dev), deployed to GitHub Pages by the
weekly workflow.

## How it works

```
ClickPy (PyPI downloads) ──┐
GitHub REST API ───────────┼─> extract/*.py ─> data/raw/*.parquet ─> dbt + DuckDB ─> data/marts/*.parquet ─> Evidence site
BigQuery (PyPI metadata) ──┘
```

- **Extract:** small Python scripts, one per source, one ISO week at a time.
- **Transform:** dbt-duckdb models, incremental by week, with tests on every model.
- **Dashboard:** Evidence, open-source edition, in `site/`.
- **Schedule:** a GitHub Actions workflow runs every Monday at 09:00 UTC, adds one week and deploys the site. After a
  change to the tool list or a mart's columns, run it by hand with `rebuild_marts` to recompute the marts' history.

Metric definitions are in [`docs/metrics.md`](docs/metrics.md), design decisions in
[`docs/decisions.md`](docs/decisions.md), and usage and cost in [`docs/costs.md`](docs/costs.md).

[`powerbi/`](powerbi/README.md) holds a Power BI report on the same data. It tests whether tools that developers build on
more than their downloads suggest go on to gain download share.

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
python extract/pypi_releases.py --week 2026-W46

dbt build --project-dir dbt --exclude mart_lead_lag   # models + tests; exports marts to data/marts/

cd site
npm ci
npm run sources
npm run build
python -m http.server 3000 --directory build   # http://localhost:3000/
```

## Scale and cost

Measured locally on 2026-11-29 and 2026-11-30 for the coverage-based list.

| | Value |
|---|---|
| Tools, weeks | 1,129 tools (1,221 PyPI packages, 1,087 GitHub repos), 104 weeks (2024-W48 to 2026-W47) |
| Rows covered | 844,882 package-days of downloads (501.8 billion reported downloads), 760,658 repo-days of stars, 2.8 million PyPI releases with a tracked dependency |
| Data per weekly run | ClickPy: 10 queries, 8,547 rows. GitHub API: ~1,090 calls. BigQuery: 0.2 GB |
| Extract time per weekly run | ClickPy 7 s; GitHub stars: above the Actions token's 1,000 calls an hour, so the step waits once for the hourly reset (up to an hour); BigQuery ~10 s |
| dbt, weekly run (incremental) | 16 s of dbt time; `mart_lead_lag` (stars vs downloads, 10,000 shuffles per tool, ~7 min) is skipped and runs on demand |
| dbt, marts rebuild (`rebuild_marts`) | 1,051 s of dbt time, almost all of it `mart_country_share` (1,047 s); 146 nodes in the project (3 seeds, 19 models, 124 tests) |
| Dashboard build | 63 s locally (one tool page with a picker); site 109 MB (48 MB zipped) |
| Workflow artifacts | warehouse 499 MB as built, 315 MB compacted, 170 MB zipped; two warehouse copies (14-day retention) and one or two sites take up to ~440 MB of the 500 MB free artifact storage |
| One-time backfill | ClickPy 13 h 11 min (14 waits for the hourly quota), GitHub stars 4,203 API calls in 14 min, BigQuery 4.5 GB |
| Cost | $0: ClickPy public server, GitHub API, BigQuery sandbox (~162 GB of the free 1 TB used in Nov 2026, mostly one-off validation) |

## Caveats

- **Downloads aren't users.** CI pipelines reinstall packages constantly.
- **PyPI's counting change.** On 24 Aug 2026 PyPI stopped counting `.metadata` requests. Earlier downloads are
  adjusted, with a typical error of 7–13% per tool in two spot checks. Installer splits before that date aren't
  reliable.
- **Stars.** GitHub only exposes stars that still exist, so past weeks can shrink slightly.
- **Canada is a small, CI-heavy slice** (under 1% of downloads).
- **Top-10 countries** come from ClickPy's country field, which reflects where the download request came from
  (often a CI or cloud region), not where developers live.

Details and the validation numbers are in the Methodology section at the bottom of the site's Overview page.
