# Metrics

## The tool list

- **Tools and packages.** `dbt/seeds/tools.csv` has one row per tool, and `dbt/seeds/tool_packages.csv` lists the
  PyPI packages whose downloads are summed into it, e.g. TensorFlow = `tensorflow` + `tensorflow-cpu`. When one
  package installs another (LangChain = `langchain` + `langchain-core` + `langchain-community`), one install counts
  more than once; the sum still tracks the tool's trend.
- **Role** (`tools.role`):
  - `choice`: a real alternative within its category. Only these get a category share.
  - `dependency`: mostly installed because another tool in the category requires it, e.g. httpcore for HTTPX.
    `attached_to` names that host tool.
  - `add-on`: extends one tool in the category, e.g. requests-toolbelt for Requests. `attached_to` names it.
  - Tools that are both chosen and pulled in as dependencies (Pydantic, attrs) stay `choice`, with a `note`.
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
Canada downloads use the package-level factor. Raw counts stay in `downloads_reported`.

Validation against BigQuery `pypi.file_downloads`, counting non-`.metadata` files without mirrors, for the 150
tools: median absolute error per tool-day was 7.4% on 2025-03-12 and 13.2% on 2026-05-13, against 54.6% and 64.4%
unadjusted. Summed over all tools, adjusted was 101.6% and 113.7% of real, against 155.1% and 175.2% raw. Errors
are largest for AI SDKs in spring 2026, whose metadata share was higher than in August.

## Download metrics (M2)

**Weekly downloads** (`int_downloads_weekly.downloads`)
Sum of a tool's daily downloads, excluding mirror installers, over one ISO week, on PyPI's current counting basis
(adjusted before 2026-08-25, see above). `downloads_reported` is the raw count.

**Category share** (`mart_category_share.share_pct`)
A tool's weekly downloads divided by the total weekly downloads of all tracked tools in its category, times 100.
Shares in a category add up to 100% each week. They are shares of the tracked tools only, not of the whole
ecosystem. Tools that are mostly installed as other packages' dependencies (urllib3, pydantic, attrs, tqdm, colorama,
httpcore) take large shares that reflect being pulled in, not being chosen.

**4-week average** (`mart_momentum.avg_4wk`)
Mean weekly downloads over the latest 4 weeks, including the current week. Smooths out holiday dips and one-off spikes.

**Momentum** (`mart_momentum.momentum_pct`, `category_rank`)
`100 x (avg_4wk / avg_4wk_12_weeks_earlier - 1)`, where `avg_4wk_12_weeks_earlier` is the 4-week average ending
12 weeks before the current week. Positive means faster recent growth. Only computed when both 4-week windows are
complete and the earlier average is above zero, so a tool's first 15 weeks have no momentum.
`category_rank` is 1 for the highest momentum in the category that week.

## GitHub metrics (M3)

Source: the GitHub REST API (`docs/decisions.md` explains why not GH Archive). One repo per tool. Some tools share a
monorepo with a larger project (PyArrow is `apache/arrow`, PySpark is `apache/spark`), so their GitHub numbers
describe the whole project.

**New stars** (`int_github_weekly.new_stars`)
Stars given during the ISO week, from `stargazers/history`. Caveat: GitHub keeps no record of unstars, so this
only counts stars that still exist today. When someone unstars, their star disappears from its original week, so
past weeks can shrink slightly between runs.

## Canada and installers (M5)

**Canada share** (`mart_canada_share.ca_share_pct`)
A tool's share of its category among downloads from Canadian IP addresses. `world_share_pct` is the same for all
countries, and `ca_minus_world_pts` is the difference in percentage points. Category-weeks without Canadian
downloads are left out.

**Installer share** (`mart_installer_share`)
Share of all tracked downloads by installer (uv, pip, poetry, other) per week. Only weeks with
`on_current_basis = true` (after the counting change) are reliable for comparing installers.

## Lead-lag (M3)

**Question:** do stars rise before downloads, and by how many weeks?

**Method** (`mart_lead_lag`): for each tool, take weekly new stars `S(t)` and the week-over-week % change in
downloads `D(t) = 100 x (downloads(t) / downloads(t-1) - 1)`. For each lag `k` from 0 to 12 weeks, compute the
Pearson correlation between `S(t-k)` and `D(t)` over all weeks where both exist. `best_lag_weeks` is the `k` with
the highest correlation, and `best_correlation` is that value. `correlation_lag_0` is shown for comparison.

**Eligible tools:** at least 52 paired weeks at every lag, and both series must vary (a constant series has no
correlation).

**Read with care:**
- Correlation doesn't prove causation. A launch or a viral post can drive both stars and downloads at the same time.
- With 13 lags tried per tool, the best one will look somewhat better than chance even with no real relationship.
  A best correlation below about 0.3 is weak.
- Download changes are noisy (holidays, CI churn), which pushes all correlations towards zero.
