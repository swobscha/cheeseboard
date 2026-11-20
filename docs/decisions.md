# Decisions

One line each: date, decision, reason.

- 2026-11-19: Downloads come from ClickPy table `pypi.pypi_downloads_per_day_by_version_by_installer_by_type_by_country` (public server `sql-clickhouse.clickhouse.com`, user `demo`). Reason: free, current to yesterday, has installer and country, and its totals match `pypi.pypi_downloads_per_day` within 0.01% for the 150 tools (4,853.3M vs 4,853.1M, week of 2026-11-09). BigQuery `pypi.file_downloads` would cost far more.
- 2026-11-19: Extract one query per project per week, and check each result against `pypi_downloads_per_day`. Reason: the public server returns at most 10,000 rows per query (the largest tool needs 8,263 per week), and it silently stops reading after 1B rows (`read_overflow_mode=break`), so a wide query can return partial totals without an error.
- 2026-11-19: Don't use ClickHouse's `github.*` tables. Reason: they look incomplete (pandas-dev/pandas shows 3 stars in all of July 2026).
- 2026-11-19: Country data exists (`country_code`), so the M5 Canada slice is possible.
- 2026-11-19: Mirror installers to exclude in M2: Nexus, bandersnatch, devpi, Artifactory. Together they are about 0.15% of downloads for the 150 tools. uv 54.7%, pip 42.0%, poetry 2.0%.
- 2026-11-19: tools.csv uses each repo's current GitHub name (5 had moved: LightGBM, coverage, msgspec, Great Expectations, dbt). GH Archive records events under the name a repo had at the time, so M3 must match on repo id or include old names.
- 2026-11-19: Replaced ONNX Runtime with spaCy. Reason: `microsoft/onnxruntime` returns 404 on GitHub (no redirect) as of today.
- 2026-11-19: OPEN: GH Archive's star events (WatchEvent) fell from about 200k a day (2024) to about 90k (late 2025) and about 6k (Nov 2026), and push events nearly stopped after Sep 2026. Stars from GH Archive can't support M3's 104-week lead-lag analysis. A different star source needs to be chosen before M3.
- 2026-11-19: BigQuery auth uses the service account `tracker-bot` (roles BigQuery Job User and BigQuery Data Viewer). The key is `gcp-key.json` in the repo root and is git-ignored.
- 2026-11-19: Python 3.12.10 (winget, user install) with a project `.venv`, and requirements pinned to the installed versions. Stay on dbt Core v1 (1.12.7); dbt v2 is out but CLAUDE.md fixes dbt-core.
- 2026-11-19: `profiles.yml` lives in the repo root so `dbt build --project-dir dbt`, run from the root, finds it.
