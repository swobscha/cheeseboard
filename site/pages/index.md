---
title: Overview
sidebar_position: 1
---

<script>
    import { highlightSeries, timeChart } from '$lib/chartOptions.js';
    import LoadingText from '$lib/LoadingText.svelte';
</script>

```sql latest
-- The latest extracted week and how many tools are tracked.
select max(week) as week, max(week_start) as week_start, count(distinct tool) as tools
from tracker.tool_profile
```

```sql momentum_weeks
-- Each week with YoY values, and whether it is the last week of its month and quarter (a week belongs to the
-- month and quarter that contain its Thursday).
with w as (
    select distinct week, week_start, week_start + interval 3 day as thursday
    from tracker.momentum
    where yoy_pct is not null
)
select week, week_start,
       strftime(thursday, '%Y-%m') != strftime(thursday + interval 7 day, '%Y-%m') as ends_month,
       quarter(thursday) != quarter(thursday + interval 7 day) as ends_quarter
from w
```

<!-- Sentences built from query results wait for them and show placeholder lines until then (LoadingText). -->
{#if latest.ready}

Adoption trends for <Value data={latest} column=tools fmt=num0/> Python developer tools from PyPI downloads and
GitHub stars, through the week of <Value data={latest} column=week_start fmt="mmm d, yyyy"/>
(<Value data={latest} column=week/>). Updated every Monday.

{:else}
<LoadingText/>
{/if}

<div class="controls">
<div class="control">
<span class="control-label">Time grain</span>
<ButtonGroup name=grain>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month" default/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>
</div>
</div>

## Year-over-year gainers and losers

```sql momentum_as_of
-- The week the momentum charts show: the latest week, or the last week of the latest complete month or quarter.
select max(week) as week, max(week_start) as week_start
from ${momentum_weeks}
where case '${inputs.grain}'
          when 'week' then true when 'month' then ends_month else ends_quarter end
```

```sql momentum_latest
-- YoY and QoQ in that week for choice tools that already had 10,000+ downloads a week a year earlier (newer tools
-- are on the Up and coming page). `jumped` names the week a tool's downloads jumped suddenly inside the YoY window.
select tool, subcategory, yoy_pct / 100.0 as yoy, qoq_pct / 100.0 as qoq, median_13wk,
       median_13wk / median_13wk_year_ago as growth_x,
       case when jump_week is not null then 'Jumped ' || jump_week end as jumped,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from tracker.momentum
where week = (select week from ${momentum_as_of}) and yoy_rank is not null and median_13wk_year_ago >= 10000
```

```sql gainers
-- The 10 fastest-growing tools year over year, leaving out tools whose downloads jumped suddenly.
select * from ${momentum_latest} where jumped is null order by yoy desc limit 10
```

```sql jumped_gainers
-- Tools that would be in the top 10 but jumped suddenly.
select string_agg(tool, ', ' order by yoy desc) as tools
from (select * from ${momentum_latest} order by yoy desc limit 10)
where jumped is not null
```

```sql losers
-- The 10 fastest-shrinking tools year over year.
select *, -yoy as decline from ${momentum_latest} order by yoy asc limit 10
```

{#if momentum_as_of.ready && gainers.ready && losers.ready}

As of <Value data={momentum_as_of} column=week/>, **<Value data={gainers} column=tool/>** grew fastest: its median
weekly downloads over the last 13 weeks are <Value data={gainers} column=growth_x fmt='[<10]0.0"×";#,##0"×"'/> the same 13 weeks a
year earlier. **<Value data={losers} column=tool/>** shrank the most (<Value data={losers} column=yoy fmt=pct0/>).

{:else}
<LoadingText/>
{/if}

<BarChart data={gainers} x=tool y=growth_x swapXY=true yFmt='[<10]0.0"×";#,##0"×"' sort=false chartAreaHeight=320 title="Top 10 by year-over-year growth (times a year earlier)"/>

{#if jumped_gainers[0]?.tools}

Left out of the chart because their downloads jumped at least 5 times within a month, which usually means another
package or a CI setup started installing them: <Value data={jumped_gainers} column=tools/>. They are marked in the
table below.

{/if}

<BarChart data={losers} x=tool y=yoy swapXY=true yFmt=pct0 sort=false chartAreaHeight=320 title="Bottom 10 by year-over-year growth" fillColor="#dc2626"/>

Quarter over quarter (the last 13 weeks against the 13 before) reacts faster but dips every December and summer:

<DataTable data={momentum_latest} link=link search=true rows=10 sort="yoy desc">
    <Column id=tool/>
    <Column id=subcategory/>
    <Column id=yoy title="YoY" fmt=pct0 contentType=delta/>
    <Column id=qoq title="QoQ" fmt=pct0 contentType=delta/>
    <Column id=median_13wk title="Median weekly downloads, 13 weeks" fmt=num0/>
    <Column id=jumped title="Sudden jump"/>
</DataTable>

```sql up_and_coming
-- How many tools qualify as up and coming in the latest week.
select count(*) filter (where qualifies) as tools
from tracker.up_and_coming
where week = (select max(week) from tracker.up_and_coming)
```

{#if up_and_coming.ready}

Newer and faster-rising tools are on <a href="/up-and-coming">Up and coming</a>: this week <Value data={up_and_coming} column=tools/> tools
grew at least twice as fast as the rest of their category over the last year.

{:else}
<LoadingText/>
{/if}

## Biggest share changes

```sql share_periods
-- The latest complete period at the chosen grain and the one before it.
select period, period_start
from (select distinct period, period_start from tracker.category_share
      where grain = '${inputs.grain}' and is_complete)
order by period desc
limit 2
```

```sql share_changes
-- Each tool's change in subcategory share between those two periods, in percentage points (all choice tools,
-- including those mostly installed by other packages, as on the Market share page by default).
with s as (
    select tool, subcategory, period, share_pct_all as share_pct
    from tracker.category_share
    where grain = '${inputs.grain}' and share_pct_all is not null
      and period in (select period from ${share_periods})
)
select tool, subcategory,
       max(share_pct) filter (where period = (select max(period) from ${share_periods})) / 100.0 as share,
       max(share_pct) filter (where period = (select max(period) from ${share_periods}))
         - max(share_pct) filter (where period = (select min(period) from ${share_periods})) as change_pts,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from s
group by tool, subcategory
having count(*) = 2
order by abs(change_pts) desc
```

{#if share_periods.ready && share_changes.ready}

From <Value data={share_periods} column=period row=1/> to <Value data={share_periods} column=period/>, the biggest move
in share was **<Value data={share_changes} column=tool/>**: a change of <Value data={share_changes} column=change_pts fmt='+0.0;-0.0'/>
points among <Value data={share_changes} column=subcategory/>.

{:else}
<LoadingText/>
{/if}

<DataTable data={share_changes} link=link search=true rows=15>
    <Column id=tool/>
    <Column id=subcategory/>
    <Column id=share title="Share" fmt=pct1/>
    <Column id=change_pts title="Change (points)" fmt='+0.0;-0.0' contentType=delta/>
</DataTable>

## Installers

```sql installers
-- Share of tracked downloads by installer per week, since PyPI's counting change. Always weekly: there are only a
-- few months since the change, so month and quarter grain would leave 1-3 points.
with i as (
    select * from tracker.installer_share
    where on_current_basis and grain = 'week'
)
select period_start, 'uv' as installer, uv_pct / 100.0 as share from i
union all select period_start, 'pip', pip_pct / 100.0 from i
union all select period_start, 'poetry', poetry_pct / 100.0 from i
union all select period_start, 'other', other_pct / 100.0 from i
order by period_start
```

```sql installers_latest
-- uv and pip in the latest week.
select uv_pct / 100.0 as uv, pip_pct / 100.0 as pip
from tracker.installer_share
where grain = 'week'
order by period desc
limit 1
```

{#if installers_latest.ready}

uv makes <Value data={installers_latest} column=uv fmt=pct1/> of these tools' downloads now, against
pip's <Value data={installers_latest} column=pip fmt=pct1/>.

{:else}
<LoadingText lines={1}/>
{/if}

<LineChart data={installers} x=period_start y=share series=installer yFmt=pct0 chartAreaHeight=280 title="Share of downloads by installer, weekly since PyPI's counting change" seriesColors={{uv: '#7c3aed', pip: '#f59e0b', poetry: '#0d9488', other: '#94a3b8'}} echartsOptions={timeChart('pct')} seriesOptions={highlightSeries}/>

<Details title="Notes and caveats">

- **Year over year** compares a tool's median weekly downloads over the last 13 weeks with the same 13 weeks a year
  earlier. Medians keep one spike week from moving it. Only choice tools that had at least 10,000 downloads a week
  a year earlier are ranked here, so tools growing from almost nothing don't fill the list; they are on Up and
  coming.
- **Sudden jumps** are left out of the growth chart. When a tool's 4-week median downloads jump to at least 5 times
  the 4 weeks before (from at least 10,000 a week), another package or a CI setup has usually started installing
  it, so its YoY growth isn't adoption. huey went from about 44,000 to over a million a week this way. These tools
  stay in the table, marked with the week of the jump.
- **At month and quarter grain**, YoY and QoQ are shown as of the last week of the latest complete month or quarter.
- **Most YoY values span PyPI's counting change** (24 Aug 2026), so the year-ago figures are adjusted estimates with
  a typical error of 7-13% per tool. A YoY change under about 15% is within that error.
- **Share changes** compare the latest two complete periods, within each subcategory and without tools mostly
  installed by other packages. At month and quarter grain each tool's value is its median week in the period, so
  one busy week doesn't count as a shift.
- **Installers** are only shown from September 2026, and always weekly whatever the page's time grain: before the
  counting change the split between installers can't be corrected reliably, and the few months since would give
  month and quarter charts only one to three points. A check against PyPI's logs on 13 May 2026, for the original 150 tools, found pip
  still slightly ahead (48.7% vs 46.5% for uv).

</Details>

<Details title="Methodology">

How the numbers on this site are made and what they leave out. The definitions mirror `docs/metrics.md` in the
repository.

### Sources

- **Downloads:** PyPI's download logs as aggregated by [ClickPy](https://clickpy.clickhouse.com/), ClickHouse's
  free public PyPI dataset, per package per day, split by installer and country.
- **GitHub:** daily new stars from the GitHub REST API (`stargazers/history`).
- **Package metadata:** PyPI's package metadata in BigQuery (`bigquery-public-data.pypi.distribution_metadata`),
  for which packages depend on which tools.
- Weeks are ISO weeks (Monday to Sunday); only complete weeks are extracted. The history covers 104 weeks.

### The tool list

- Each category includes every real alternative found with at least about 1,000 downloads a week. Candidates came
  from curated lists, PyPI classifiers and the packages most often declared next to the category's tools; every
  candidate considered is listed in `docs/tool-candidates.csv`.
- A tool can be several packages (TensorFlow is `tensorflow` + `tensorflow-cpu`); their downloads are summed.
- Each tool has a role: **choice** (a real alternative), **dependency** (mostly installed because another tool
  needs it, e.g. httpcore for HTTPX, or Narwhals for Plotly) or **add-on** (extends one tool, e.g. pytest-cov).
  Only choice tools get a market share.
- Each choice tool has a **subcategory**: what it does within its category (testing has test runners, mocks and
  fakes, test data and others). Shares compare tools within a subcategory, so pytest isn't ranked against Faker.
- Choice tools whose downloads come mostly from other packages installing them (PyArrow, attrs, colorama, tqdm and
  about 40 others) are marked **mixed**. Shares include them by default; the share pages can leave them out.
- Alternatives with about 500-1,000 downloads a week are kept as **below the floor**: they appear in Up and coming
  and the tool profiles, but not in shares or rankings.

### Metrics

- **Weekly downloads:** a tool's downloads over one week, mirror installers excluded, on PyPI's current counting
  basis.
- **Time grains:** a week belongs to the month and quarter containing its Thursday. At month and quarter grain a
  tool's value is its median weekly downloads over the period.
- **Market share:** a choice tool's downloads divided by the total of its subcategory's choice tools, mixed tools
  included unless left out (ratio of medians at month and quarter grain). Shares are of the tracked tools, not the
  whole ecosystem.
- **Attach ratio:** a dependency's or add-on's downloads divided by its host tool's.
- **YoY and QoQ:** the median weekly downloads of the last 13 weeks against the same 13 weeks a year earlier (YoY)
  or the 13 weeks before (QoQ).
- **Sudden jump:** a tool's 4-week median downloads at least 5 times the 4 weeks before, from at least 10,000 a
  week. Tools that jumped inside the YoY window are left out of growth charts and Up and coming.
- **Up and coming:** downloads grew at least twice as much as the rest of the category's over a year (or the tool is
  new), beating the year-earlier week in at least 9 of the last 13 weeks, with a median of at least 5,000 a week, a
  year-ago median under 100,000 a week, and no sudden jump.
- **Dependency share:** of the packages released in a period that depend on a subcategory's tools, the % that
  depend on each tool. Each package counts once, whatever its downloads.
- **Country share:** market share computed on one country's downloads; the country is that of the downloading IP
  address.

### PyPI's counting change (24 Aug 2026)

On 24 August 2026 PyPI stopped counting requests for `.metadata` files, which installers fetch while resolving
dependencies without downloading the package. Before then these made up most "downloads" for many tools, so raw
counts fall by up to 90% overnight.

To keep two years comparable, downloads up to 24 Aug are scaled down. For each package and installer, the scale is
the median daily downloads in the 4 weeks after the change divided by the 4 weeks before. Raw counts are kept.
Checked against PyPI's real non-metadata counts in BigQuery for the original 150 tools on two sample days:

| Sample day | Typical error, adjusted | Typical error, raw | All tools, adjusted vs real | All tools, raw vs real |
|---|---|---|---|---|
| 12 Mar 2025 | 7% | 55% | 102% | 155% |
| 13 May 2026 | 13% | 64% | 114% | 175% |

Much better than raw counts but not exact: the metadata share drifts over time, so some AI SDKs in spring 2026 are
still overstated. Treat pre-change levels as estimates.

### Exclusions and known biases

- **Mirror installers** (bandersnatch, Nexus, Artifactory, devpi, z3c.pypimirror, pep381client) are removed.
- **Downloads aren't users.** CI pipelines reinstall packages constantly, so heavy CI users weigh more than people.
- **Every popular tool is partly installed by other packages** (Pydantic by FastAPI and the AI SDKs, for
  example). Shares count those installs; the tools where they are most of the downloads are marked mixed and can be
  left out on the share pages. Their shares partly reflect how popular the packages pulling them in are.
- **Multi-package tools** count one install more than once when one package installs another (LangChain); the sum
  still tracks the trend.
- **Unstars are invisible.** GitHub keeps no record of removed stars, so past weeks can shrink slightly.
- **Monorepos.** PyArrow (`apache/arrow`) and PySpark (`apache/spark`) share a repository with a larger project.
- **Countries are where installs run.** CI runners and cloud regions count where they are, which is why
  Singapore, Ireland and the Netherlands rank high.
- **Why not GH Archive?** Its star events collapsed from mid-2025; `docs/decisions.md` has the details.

### Cost per run

Everything runs on free tiers; `docs/costs.md` logs every billed query and API call. One weekly run, measured on
29 Nov 2026 for 1,129 tools:

| Step | Usage | Time | Cost |
|---|---|---|---|
| Downloads (ClickPy) | 10 queries, 8,547 rows | 7 s | $0 (public server) |
| Stars (GitHub API) | ~1,090 calls, one per repository | up to an hour: over the 1,000 calls an hour allowed, so it waits once for the reset | $0 |
| Package metadata (BigQuery) | ~0.2 GB scanned, capped at 20 GB per query | ~10 s | $0 (1 TB a month free) |
| Transformations (dbt) | adds one week | ~16 s | $0 |
| Dashboard build | 109 MB site | ~1 min | $0 |
| Storage between runs | 170 MB warehouse (zipped), two copies kept | | $0 (500 MB free) |

</Details>
