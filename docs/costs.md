# Costs

Everything runs on free tiers. BigQuery numbers are dry-run `totalBytesProcessed` unless marked "billed".
Free tiers: BigQuery sandbox (1 TB of scanning per month, no billing account), ClickPy's public `demo` user
(per IP, per hour: 60 queries, 60,000 result rows), GitHub REST API (5,000 calls/hour with a personal token,
1,000/hour with the GitHub Actions token).

## Weekly run (1,129 tools, measured locally 2026-11-29)

| Step | Usage | Time |
|---|---|---|
| ClickPy downloads (`extract/clickpy.py`) | 10 queries, 8,547 result rows | 7 s |
| GitHub stars (`extract/github_stars.py`) | ~1,090 API calls (one per repo) | over the Actions token's 1,000/hour, so one wait for the hourly reset (up to 60 min) |
| BigQuery (`extract/pypi_releases.py`) | ~0.2 GB | ~10 s |
| `dbt build --exclude mart_lead_lag` (incremental; 135 nodes: 3 seeds, 18 models, 114 tests) | adds 1 week: 8,547 download rows, ~7,600 star rows, ~1,100 rows per tool per weekly model | 16 s dbt time |
| Dashboard build (Evidence, one tool page with a picker) | site 109 MB, 48 MB zipped | 63 s locally |
| Artifacts | warehouse 499 MB as built, 315 MB compacted, 170 MB zipped | |

**Full rebuild vs weekly run** (dbt, 104 weeks): a full rebuild took 433 s of dbt time, almost all `mart_lead_lag`
(422 s), which rebuilds from the whole history every time. Since 2026-11-29 the weekly run skips it (its page is off the
site); before that a weekly run took 412 s, 408 s of it `mart_lead_lag`. It runs on demand with
`dbt build --project-dir dbt --select mart_lead_lag`.

## Backfill (one-time, 104 weeks, 2024-W47 to 2026-W46)

| Source | Usage | Wall time |
|---|---|---|
| ClickPy | 13 queries (8 weeks each), ~109k result rows; limited by the 60,000 rows/hour quota | 119 min |
| GitHub stars | 599 API calls | 2.5 min |

## Re-backfill for the coverage-based list (one-time, 104 weeks, 2024-W48 to 2026-W47, 2026-11-29)

1,129 tools, 1,221 packages, 1,087 repos, 11 countries.

| Source | Usage | Wall time |
|---|---|---|
| ClickPy (`extract/backfill_clickpy.py`) | 130 queries (13 runs of 8 weeks; per run 1 completeness check and 9 package chunks of up to 150), 844,882 result rows; 14 waits for the hourly 60,000-row quota; one restart after the reconciliation stopped on amd-gaia (see `decisions.md`) | 13 h 11 min |
| GitHub stars (`extract/github_stars.py --weeks 104`) | 4,203 API calls (personal token) | 14 min |
| BigQuery (`extract/pypi_releases.py --weeks 104`) | 4.511 GB, logged below | |

**Weekly ClickPy extract on the new list** (2026-W47 re-run): 10 queries, 8,547 rows, 7 s; identical to the
backfilled file.

## Tool list research (one-time, 2026-11-28, `extract/find_candidates.py`)

| Source | Usage |
|---|---|
| ClickPy | 3 queries for the package universe (monthly downloads ≥ 2,000; 90,642 packages), 2 queries for median weekly downloads of candidates (1,661 packages, 2026-W44..W47) |
| BigQuery | candidate metadata and co-dependencies: billed rows in the log below |
| GitHub REST API | 1,089 calls (`GET /repos/{repo}`) to check each included repo's current name |

## BigQuery reference sizes (dry runs, M1)

| Source | Query shape | Bytes |
|---|---|---|
| GH Archive, 1 day (2025-01-15) | `type, repo.name, actor.login, created_at` | 0.333 GB |
| GH Archive, 104 weeks | same | 169.7 GB (not used: see decisions.md) |
| `pypi.distribution_metadata`, 1 month (2026-10) | `name, version, requires_dist, upload_time, packagetype` | 0.360 GB |
| `pypi.distribution_metadata`, 2 years | same | 4.48 GB |
| `pypi.distribution_metadata`, all history | same | 7.16 GB |
| `pypi.file_downloads`, 150 tools, 1 week, without `.metadata` | `timestamp, project, installer, country, file.filename` | 142 GB (2025-01) to 453 GB (2026-08) |
| `pypi.file_downloads`, 150 tools, 2024-11-18..2026-08-24 | same | 22,217 GB (not feasible on the free tier) |

Estimated steady state from M5 onward: about 0.4 GB/month for `distribution_metadata`.

## Log of billed BigQuery queries

The extract scripts append a row per run. Total billed in November 2026 before M5: 85.2 GB of the 1,000 GB free.

| Date | Query | Billed |
|---|---|---|
| 2026-11-19 | GH Archive event counts by type, 2 days (M1 check) | 0.048 GB |
| 2026-11-19 | GH Archive event counts by type, 35 sample days 2024-01..2026-11 (M1 check) | 1.778 GB |
| 2026-11-20 | `file_downloads`: Textual daily counts 2026-08-17..09-02 (counting-change check) | 2.584 GB |
| 2026-11-20 | `file_downloads`: Textual by file suffix and installer, 2026-08-20 | 1.476 GB |
| 2026-11-20 | `file_downloads`: 150 tools, non-metadata counts on 2025-03-12 and 2026-05-13 (adjustment validation; cap raised to 85 GB) | 79.305 GB |
| 2026-11-20 | `distribution_metadata` releases with tracked deps, context 2023-01-01 to 2024-11-18 | 1.603 GB |
| 2026-11-20 | `distribution_metadata` releases with tracked deps, 2024-W47 to 2026-W46 | 4.486 GB |
| 2026-11-20 | `distribution_metadata` releases with tracked deps, 2026-W46 to 2026-W46 | 0.170 GB |
| 2026-11-20 | `file_downloads`: 150 tools, non-metadata counts by installer on 2026-05-13 (installer-split validation; cap raised to 60 GB) | 56.445 GB |
| 2026-11-20 | `distribution_metadata` releases with tracked deps, 2026-W46 to 2026-W46 | 0.172 GB |
| 2026-11-23 | `distribution_metadata` releases with tracked deps, 2026-W47 to 2026-W47 | 0.195 GB |
| 2026-11-28 | `distribution_metadata` releases with tracked deps, 2026-W47 to 2026-W47 | 0.195 GB |
| 2026-11-28 | `distribution_metadata` candidate discovery: co-dependencies of tracked tools, 2026 | 2.742 GB |
| 2026-11-28 | `distribution_metadata` candidate discovery: latest summary and classifiers since 2025 | 5.529 GB |
| 2026-11-29 | `distribution_metadata` releases with tracked deps, 2024-W48 to 2026-W47 | 4.511 GB |
| 2026-11-30 | `distribution_metadata` releases with tracked deps, 2026-W48 to 2026-W48 | 0.089 GB |
| 2026-11-30 | `distribution_metadata` releases with tracked deps, 2026-W48 to 2026-W48 | 0.089 GB |
| 2026-11-30 | `distribution_metadata` releases with tracked deps, 2026-W48 to 2026-W48 | 0.088 GB |
| 2026-12-07 | `distribution_metadata` releases with tracked deps, 2026-W49 to 2026-W49 | 0.223 GB |
| 2026-12-15 | `distribution_metadata` releases with tracked deps, 2026-W50 to 2026-W50 | 0.099 GB |
| 2026-12-21 | `distribution_metadata` releases with tracked deps, 2026-W51 to 2026-W51 | 0.237 GB |
| 2026-12-28 | `distribution_metadata` releases with tracked deps, 2026-W52 to 2026-W52 | 0.184 GB |
