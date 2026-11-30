# Metrics

## The tool list

- **Tools and packages.** `dbt/seeds/tools.csv` has one row per tool, and `dbt/seeds/tool_packages.csv` lists the
  PyPI packages whose downloads are summed into it, e.g. TensorFlow = `tensorflow` + `tensorflow-cpu`. When one
  package installs another (LangChain = `langchain` + `langchain-core` + `langchain-community`), one install counts
  more than once; the sum still tracks the tool's trend.
- **Role** (`tools.role`):
  - `choice`: a real alternative within its subcategory. Only these get a market share.
  - `dependency`: mostly installed because another tool requires it, e.g. httpcore for HTTPX. `attached_to` names
    that host tool, usually in the same category; Narwhals (dataframes) is mostly installed by Plotly (plotting).
  - `add-on`: extends one tool in the category, e.g. requests-toolbelt for Requests. `attached_to` names it.
- **Subcategory** (`tools.subcategory`, choice tools only): what the tool does within its category, so shares
  compare tools that do the same job. 58 in all, e.g. testing has test runners, coverage and mutation, mocks and
  fakes, test data, property-based and fuzzing, browser and UI testing, load testing, assertions and helpers, test
  environments. Web frameworks and HTTP clients have one subcategory each.
- **Mixed** (`tools.mixed`, choice tools only): true when most of the tool's downloads come from other packages
  installing it (PyArrow, attrs, jsonschema, colorama, tqdm, Keras; 43 tools, set from each tool's note). Every
  popular tool gets some downloads this way (Pydantic through FastAPI and the AI SDKs); `mixed` marks the ones where
  it is most of them.
- **Floor.** Every real alternative with at least ~1,000 downloads a week is included. Alternatives at
  ~500-1,000 a week are kept with `below_floor = true`: they only feed Up and coming and the tool profiles.
- **Coverage.** Per category, the share of the downloads of all real alternatives found that the included tools
  account for. Candidates came from research lists, PyPI classifiers and summaries, and the packages most often
  declared next to the category's tools; the record of every candidate is `docs/tool-candidates.csv`.

## Source definitions

- **Download:** one file download recorded in PyPI's logs, as aggregated by ClickPy. It includes CI and automated
  installs, so it measures installs, not people.
- **Mirror installer:** a download made by a package mirror: bandersnatch, Nexus, Artifactory, devpi,
  z3c.pypimirror, pep381client. These are removed from every metric below and kept in
  `mirror_downloads_excluded` so the removal can be checked.
- **ISO week:** Monday to Sunday, labelled `YYYY-Www`. Only complete weeks are extracted.
- **Country:** the country of the downloading IP address, as ClickPy records it. `dbt/seeds/countries.csv` lists
  Canada plus the 10 countries with the most tracked downloads over 2026-W35..W47. CI runners and cloud regions
  count where they run (Singapore, Ireland and the Netherlands rank high for that reason), so a country's share
  describes installs made there, not its developers.

## PyPI counting change adjustment

On 2026-08-24 PyPI stopped counting `.metadata` requests (installers fetch these while resolving, without
downloading the package). Before then they were most of the count for many tools. `int_metadata_factors` computes,
per package and installer bucket (pip, uv, poetry, other), `factor = median daily downloads 2026-08-25..09-21 /
median daily downloads 2026-07-27..08-23`, capped at 1. Days up to and including 2026-08-24 are multiplied by it.
Country columns use the package-level factor. Raw counts stay in `downloads_reported`.

Validation against BigQuery `pypi.file_downloads`, counting non-`.metadata` files without mirrors, for the 150
tools: median absolute error per tool-day was 7.4% on 2025-03-12 and 13.2% on 2026-05-13, against 54.6% and 64.4%
unadjusted. Summed over all tools, adjusted was 101.6% and 113.7% of real, against 155.1% and 175.2% raw. Errors
are largest for AI SDKs in spring 2026, whose metadata share was higher than in August.

## Grains: week, month, quarter

Every share mart has `grain` (`week`, `month`, `quarter`), `period` (`2026-W46`, `2026-11`, `2026-Q4`),
`period_start` and `is_complete` (`int_week_periods`).
- A week belongs to the month and quarter that contain its Thursday (the ISO rule), so each week is in exactly one.
- `is_complete` is false until every week of the period has been extracted (the latest month is usually partial).
- **Ratio of medians.** At month and quarter grain, a tool's value is its median weekly downloads over the period's
  weeks (`weekly_downloads`), and a share is that median divided by the sum of the medians of the tools it is shared
  among. One spike week barely moves a median, and shares still add up to 100%. A tool's median covers the weeks it
  has data, so in the month it first appears it can be a little high.

## Download metrics

**Weekly downloads** (`int_downloads_weekly.downloads`)
Sum of a tool's daily downloads (all its packages), excluding mirror installers, over one ISO week, on PyPI's
current counting basis (adjusted before 2026-08-25, see above). `downloads_reported` is the raw count.

**Market share** (`mart_category_share.share_pct`, `share_pct_all`)
A choice tool's weekly downloads (median for month and quarter) divided by the total of its subcategory's choice
tools above the floor, times 100. Dependencies, add-ons and below-floor tools get no share, so a library pulled in
by others (urllib3, httpcore) doesn't crowd out the tools people choose. Shares are of the tracked tools only, not
of the whole ecosystem.
- `share_pct_all` includes `mixed` tools and is the dashboard's default (since 2026-11-29): an install pulled in by
  another package is still part of the market. `share_pct` leaves them out (null for them), the split among tools
  people pick directly. In dataframe libraries in 2026-10, pandas has 54.2% with PyArrow and 82.7% without it; in 7
  of the 19 subcategories with mixed tools the leader changes (tqdm over progressbar2, accelerate over Lightning).
- Before 2026-11-29 shares were per category, which ranked pytest against Faker and Playwright, and Click against
  tqdm and colorama.

**Sudden jump** (`int_download_jumps.is_jump`, `mart_momentum.jump_week`, `mart_up_and_coming.jump_week`)
`is_jump` is true in week t when the median of weeks t-3..t is at least 5 × the median of weeks t-7..t-4, both
windows complete, and the earlier median is at least 10,000 a week. Such a jump usually means another package or a
CI setup started installing the tool (huey 44k → 1.2M a week in 2025-W47..W50, pytest-json-ctrf 14k → 1M around
2025-W51), not that people chose it. `jump_week` is the latest jump in weeks t-64..t, the span of the YoY windows;
31 tools had one in 2026-W47. Smaller tools are not flagged, since launches and noise make them jump too.

**Attach ratio** (`mart_attach_ratio.attach_ratio`; shown on the site as "attach rate", a %)
A dependency's or add-on's weekly downloads divided by its host's (`tools.attached_to`), ratio of medians for month
and quarter. httpcore near 1.0 means nearly every HTTPX install brings it; an add-on at 0.3 would mean about one
host install in three adds it. Above 1, other packages pull it in too.

**Year-over-year and quarter-over-quarter momentum** (`mart_momentum.yoy_pct`, `qoq_pct`)
- `median_13wk`: median weekly downloads over weeks t-12..t.
- `yoy_pct = 100 x (median_13wk / median_13wk_year_ago - 1)`, against weeks t-64..t-52.
- `qoq_pct = 100 x (median_13wk / median_13wk_prior - 1)`, against weeks t-25..t-13. Reacts faster, but seasonal
  (December and summer dips).
- Only computed when both windows have all 13 weeks and the base median is above zero. With 104 weeks of history,
  YoY exists for the latest 40 weeks.
- `yoy_rank` and `qoq_rank` rank the subcategory's choice tools above the floor (1 = fastest growth).
- The site's YoY gainers and losers only show tools with `median_13wk_year_ago` of at least 10,000 a week; below
  that, growth from almost nothing (tracecov +233,667% from 3 a week) fills the list. Up and coming covers those.
  The gainers chart also leaves out tools with a `jump_week`; the table keeps them, marked.
- YoY usually compares adjusted pre-change downloads with current ones, so it carries the adjustment's error
  (typically 7-13% per tool, see above). A YoY change smaller than ~15% is within that error.

**Up and coming** (`mart_up_and_coming.qualifies`)
For choice tools (below-floor ones included) and add-ons, per week. A tool qualifies when all of these hold:
- `ratio = median_13wk / median_13wk_year_ago` is at least 2 × `category_ratio`, or nothing was downloaded a year
  ago. `category_ratio` is the same ratio for the rest of the category: the other choice and add-on tools' 13-week
  medians summed, now against a year ago (1 if they had nothing a year ago). `ratio_vs_category = ratio /
  category_ratio`;
- `weeks_beating_year_ago` (of the last 13 weeks, those above their own week 52 weeks earlier) is at least 9;
- `median_13wk` is at least 5,000 and `median_13wk_year_ago` under 100,000;
- `jump_week` is null (no sudden jump in weeks t-64..t).

Weeks without downloads count as 0, so new tools can qualify. Growth is measured against the category (not the
subcategory, so add-ons have peers) because tracked downloads as a whole roughly doubled in a year: a fixed "2× a
year ago" let 522 of 1,078 tools qualify in 2026-W47, against 202 with the category rule (category growth there runs
from 1.9× in ML to 4.4× in AI/LLM SDKs). In 2026-W47, 201 tools pass the growth rules and 96 also pass the size
limits and the jump rule. Of the 201, 38 already had 100,000+ downloads a week a year ago (45 have 1M+ now:
FastAPI, pydantic-settings), 51 have under 5,000 a week now, and 20 had jumped (pytest-json-ctrf, huey); the groups
overlap. Below-floor tools are still tracked and qualify once they pass 5,000 a week.

## Dependency share

**Dependency share** (`mart_dependency_share.dependent_pct`)
Of the PyPI packages released in a period that declare a core dependency (`requires_dist`, extras excluded) on at
least one choice tool of a subcategory, the % that depend on each tool. Mixed tools stay in: this counts what
authors declare, not downloads.
- Unweighted: each dependent package counts once, whatever its downloads, so it measures what package authors
  build on, not install volume.
- Each package counts once per period, with its latest release in the period. Month and quarter count distinct
  packages over the whole period rather than a median of weekly counts, so tools with few dependents stay stable.
- A tool's own packages are not its dependents (langchain-community depending on langchain-core).
- Non-exclusive: a package depending on both Requests and HTTPX counts for both, so a subcategory's values add up
  to more than 100%. Read them as bars or lines, never as a pie.
- Only packages that release in the period are seen. Long-stable packages that never release are missed.
- Packages built on an AI/LLM SDK count like any other: they are part of the market. They release often and mostly
  use HTTPX. A one-off check on 2026-11-29 without them moved 2026-Q3 from HTTPX 47.9% vs Requests 45.9% to
  HTTPX 41.7% vs Requests 50.5%. The `*_no_ai` columns behind that check were removed on 2026-11-30.

## GitHub metrics

Source: the GitHub REST API (`docs/decisions.md` explains why not GH Archive). One repo per tool. Some tools share a
monorepo with a larger project (PyArrow is `apache/arrow`, PySpark is `apache/spark`), so their GitHub numbers
describe the whole project.

**New stars** (`int_github_weekly.new_stars`)
Stars given during the ISO week, from `stargazers/history`. Caveat: GitHub keeps no record of unstars, so this
only counts stars that still exist today. When someone unstars, their star disappears from its original week, so
past weeks can shrink slightly between runs.

## Countries and installers

**Country share** (`mart_country_share.share_pct`, `share_pct_all`)
The market share computed on one region's downloads: `WORLD`, a country in `dbt/seeds/countries.csv` (e.g. `CA`),
or the rest of the world for that country (`REST_CA` = World minus Canada, one for each country). Same rules as
market share (choice tools above the floor, within a subcategory, with and without mixed tools, ratio of medians).
Periods where a region has no downloads in the subcategory are left out. Comparing a country with its rest of the world, or with another country, means the two
sides never overlap; comparing the US (75% of downloads) with World would mostly compare it with itself.

**Installer share** (`mart_installer_share`)
Share of all tracked downloads by installer (uv, pip, poetry, other), per week, month and quarter (ratio of medians).
Only periods with `on_current_basis = true` (after the counting change) are reliable for comparing installers.

## Lead-lag

**Question:** do stars rise before downloads, and by how many weeks?

Not on the site and not in the weekly run since 2026-11-29; `data/marts/mart_lead_lag.parquet` is the 2026-11-29
snapshot used by the report's finding 3. Rebuild with `dbt build --project-dir dbt --select mart_lead_lag`.

**Correlation** (`mart_lead_lag`): for each tool, take weekly new stars `S(t)` and the week-over-week % change in
downloads `D(t) = 100 x (downloads(t) / downloads(t-1) - 1)`. For each lag `k` from 0 to 12 weeks, compute the
Pearson correlation between `S(t-k)` and `D(t)`, over the same weeks `t` for every lag (those with `D(t)` and stars
for t-12..t). `best_lag_weeks` is the `k` with the highest correlation (`best_correlation`); `correlation_lag_0` is
shown for comparison.

**Is it real?**
1. **Permutation test** (`p_value`): `D` is shuffled across weeks (`lead_lag_shuffles` times, 10,000 by default).
   Each shuffle keeps its best correlation over all 13 lags, so trying 13 lags is accounted for.
   `p_value = (1 + shuffles at least as high as observed) / (shuffles + 1)`, so it can't go below 1 / (shuffles + 1).
2. **Benjamini-Hochberg** (`q_value`): with hundreds of tools tested, some get small p-values by chance. `q_value`
   is the false-discovery-rate-adjusted p-value; among tools with `q_value <= 0.05`, at most about 5% are expected to
   be false finds.
3. **Out of sample** (`year1_best_lag`, `year2_correlation`, `year2_p_value`): the best lag is picked on the first
   52 weeks only, then that lag's correlation is measured on the later weeks (`year2_weeks`), with a one-sided
   p-value from Fisher's z. A real lead should hold up on data it wasn't picked on.

`passes` is true when `q_value <= 0.05`, `year2_correlation > 0` and `year2_p_value <= 0.05`.

**Eligible tools:** above the floor, with a GitHub repo, at least 52 weeks with a download change and 13 weeks of
stars before it, and both series varying at every lag.

**Read with care:**
- Correlation doesn't prove causation. A launch or a viral post can drive both stars and downloads at the same time.
- Shuffling assumes the weeks are interchangeable when nothing links the two series. Download changes have little
  week-to-week memory, so that roughly holds; seasonal dips shared by both series could still slip through, which
  the out-of-sample check guards against.
- The later weeks are only about 38 of a 104-week history, so the out-of-sample check has limited power: a real but
  weak lead can fail it.
- **Resolution limit:** with 10,000 shuffles p can't go below 1/10,001 (about 1e-4), while BH over ~1,000 tools
  needs about 0.05/1,000 = 5e-5 for the single strongest tool. So one strong tool can't pass on its own; several
  must sit at the minimum p together (7 did in 2026-W47, giving q = 0.0145).
- **Lag 0 is "same week", not a lead.** A tool whose best lag is 0 has stars and downloads moving together, which a
  launch explains as well as stars leading.
- Download changes are noisy (holidays, CI churn), which pushes all correlations towards zero.
