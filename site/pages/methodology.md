---
title: Methodology
---

How the numbers on this site are made, what they leave out, and what a weekly refresh costs. The definitions here
mirror `docs/metrics.md` in the repository.

## Sources

- **Downloads:** PyPI's download logs as aggregated by [ClickPy](https://clickpy.clickhouse.com/), ClickHouse's free
  public PyPI dataset. One row per tool per day, split by installer and country.
- **GitHub:** the GitHub REST API: daily new stars (`stargazers/history`), commits on the default branch, and
  published releases.
- **Tools:** 150 tools, 15 in each of 10 categories, listed in `dbt/seeds/tools.csv`.

Weeks are ISO weeks (Monday to Sunday) and only complete weeks are shown.

## Metrics

**Weekly downloads.** A tool's downloads over one week, excluding mirror installers, on PyPI's current counting
basis (see below).

**Category share.** A tool's weekly downloads divided by the total for the 15 tracked tools in its category. Shares
add up to 100% each week.

**Momentum.** The latest 4-week average of weekly downloads compared with the 4-week average 12 weeks earlier, as a %
change. A tool needs 16 weeks of data before it gets a momentum value.

**New stars.** Stars given during the week. **Contributors.** Distinct people committing to the default branch.
**Releases.** GitHub releases published, drafts excluded.

**Lead-lag.** For each tool, the Pearson correlation between weekly new stars and the week-over-week % change in
downloads, with stars leading by 0 to 12 weeks. The lag with the highest correlation is the "best lag". Tools need at
least 52 weeks of paired data.

**Switching.** For every package on PyPI that requires a tracked tool, each release's required dependencies (not
optional extras) are compared with the package's previous release. A switch is a release that drops one tracked
tool and adds another from the same category. Counted as distinct packages per quarter. Source: PyPI's package
metadata in BigQuery (`bigquery-public-data.pypi.distribution_metadata`), from 2023 so the first releases in the
window have something to compare with.

**Canada vs world.** A tool's share of its category among downloads from Canadian IP addresses, compared with its
share worldwide. Canadian downloads before the counting change are adjusted with the tool's overall factor.

## PyPI's counting change (24 Aug 2026)

On 24 August 2026 PyPI stopped counting requests for `.metadata` files, which installers such as uv and pip
fetch while resolving dependencies without downloading the package itself. Before that date these made up most
"downloads" for many tools (90% of Textual's on 20 Aug), so raw counts fall by up to 90% overnight.

To keep two years comparable, downloads up to 24 Aug are scaled down. For each tool and installer, the scale is
the median daily downloads in the 4 weeks after the change divided by the 4 weeks before. Raw counts are kept.

**How good is it?** Checked against PyPI's real non-metadata counts in BigQuery for 150 tools on two sample days:

| Sample day | Typical error, adjusted | Typical error, raw | All tools, adjusted vs real | All tools, raw vs real |
|---|---|---|---|---|
| 12 Mar 2025 | 7% | 55% | 102% | 155% |
| 13 May 2026 | 13% | 64% | 114% | 175% |

It is much better than raw counts but not exact. The metadata share drifts over time, so some AI SDKs in spring
2026 are still overstated (Pydantic AI by about 4x, LiteLLM by about 2x). Treat pre-change levels as estimates.

The split between installers is less reliable than the totals. On 13 May 2026 the adjusted series put uv at 50.2%
of downloads and pip at 45.6%, while PyPI's real counts were 46.5% and 48.7%. So installer shares are only charted
from September 2026 onward.

## Exclusions

- **Mirror installers** (bandersnatch, Nexus, Artifactory, devpi, z3c.pypimirror, pep381client) are removed. They are
  about 0.15% of downloads for these tools.
- **Bots** (accounts ending in `[bot]`) are removed from commits and contributors.
- **Draft releases** are not counted.

## Known biases

- **Pre-August 2026 downloads are estimates** (see the counting change above).
- **Momentum reacts to spikes.** A single huge week in either 4-week window moves it a lot (Daft's one-week spike
  in late August 2026 made it the biggest loser through November).
- **Downloads aren't users.** CI pipelines reinstall packages constantly, so busy projects and heavy CI users weigh
  more than people.
- **Dependencies inflate shares.** urllib3, pydantic, attrs, tqdm, colorama and httpcore are mostly installed because
  other packages need them, not because someone chose them.
- **Unstars are invisible.** GitHub keeps no record of removed stars, so star history only counts stars that still
  exist and past weeks can shrink slightly between runs.
- **Monorepos.** PyArrow (`apache/arrow`) and PySpark (`apache/spark`) share a repository with a larger project, so
  their GitHub numbers describe the whole project.
- **Correlation isn't causation**, and trying 13 lags per tool flatters the best one.
- **Switching counts packages, not users.** A hobby package and a framework count the same, and some packages
  switch back later.
- **Canada is small.** Under 1% of downloads, and country comes from the download's IP address, so Canadian CI
  runners and cloud servers count as Canada.
- **Why not GH Archive?** Its star events collapsed from mid-2025, and GitHub hid stargazer lists in mid-2026. The
  repository's `docs/decisions.md` has the details.

## Cost per run

Everything runs on free tiers.

Measured on the 2026-W46 refresh:

| Item | Weekly run |
|---|---|
| ClickPy (downloads) | 2 queries, 1,050 rows, 5 seconds, free public server |
| GitHub API (stars, commits, releases) | 505 calls, about 6 minutes (GitHub Actions allows 1,000 per hour) |
| BigQuery (package releases for switching) | 0.17 GB, 10 seconds |
| dbt build (69 models and tests) | about 10 seconds of dbt time; a full rebuild takes about 20 |
| Cost | $0 |
