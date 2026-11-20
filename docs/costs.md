# Costs

All numbers measured on 2026-11-19 (M1). BigQuery numbers are dry-run `totalBytesProcessed` unless marked "billed".
Free tier: BigQuery sandbox, 1 TB of query scanning per month, no billing account.

## Bytes per source

| Source | Query shape | Bytes |
|---|---|---|
| ClickPy (ClickHouse public server) | 150 tools, 1 week, by project/day/installer/country | 0 billed (free public server). Reads ~241M rows / ~0.8 GB on their side, ~3 s |
| GH Archive, 1 day (2025-01-15) | `type, repo.name, actor.login, created_at` | 0.333 GB |
| GH Archive, 1 day (2025-11-15) | same | 0.219 GB |
| GH Archive, 1 day (2026-11-16) | same | 0.012 GB (archive volume collapsed, see decisions.md) |
| GH Archive, 1 week (2025-11-10..16) | same | 1.567 GB |
| GH Archive, 104 weeks (2024-11-18..2026-11-15) | same | 169.7 GB |
| `pypi.distribution_metadata`, 1 month (2026-10) | `name, version, requires_dist, upload_time, packagetype` | 0.360 GB |
| `pypi.distribution_metadata`, 1 quarter (2026-Q3) | same | 0.829 GB |
| `pypi.distribution_metadata`, 2 years | same | 4.48 GB |
| `pypi.distribution_metadata`, all history | same | 7.16 GB |

Notes:
- GH Archive `day` tables have no partitioning or clustering, so bytes depend only on the columns selected,
  not on the repo filter.
- `distribution_metadata` is partitioned by month on `upload_time`, so a date filter prunes it.
- The 20 GB `maximum_bytes_billed` default means the GH Archive backfill must run in chunks (about 12 weeks
  per query at 2025 volumes).

## Estimated monthly total

| Item | GB per month |
|---|---|
| Weekly GH Archive extract (4.3 weeks x at most 1.6 GB) | about 7 |
| `distribution_metadata` (one month of new releases) | about 0.4 |
| **Steady state** | **about 8 GB of 1,000 GB free** |
| One-time backfill (GH Archive 104 weeks + 2 years of metadata) | about 175 GB, fits in one month |

## Log of billed queries

| Date | Query | Billed |
|---|---|---|
| 2026-11-19 | GH Archive event counts by type, 2 days (M1 check) | 0.048 GB |
| 2026-11-19 | GH Archive event counts by type, 35 sample days 2024-01..2026-11 (M1 check) | 1.778 GB |
