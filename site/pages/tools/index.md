---
title: Tool profiles
sidebar_position: 7
---

<script>
    import { compactAxis, zoomTime } from '$lib/chartOptions.js';
    import LoadingText from '$lib/LoadingText.svelte';
    // Evidence already imports `browser` and `page` into every page. Links from other pages open /tools?tool=<slug>; the picker starts on that tool.
    const wanted = browser ? $page.url.searchParams.get('tool') : null;
</script>

```sql tool_list
-- Every tool for the picker; the value is the URL slug.
select distinct tool, regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as slug
from tracker.tool_profile
order by lower(tool)
```

<!-- The picker is rendered in the browser only: a prerendered picker would keep its fallback and ignore ?tool= -->
<div class="controls">
<div class="control">
<span class="control-label">Tool</span>
{#if browser}
<Dropdown data={tool_list} name=tool value=slug label=tool defaultValue={wanted ?? 'pytest'}/>
{/if}
</div>
</div>

```sql tool_weeks
-- The chosen tool's weekly rows, with its share among all its subcategory's choice tools (Market share's default).
select *, share_pct_all / 100.0 as share
from tracker.tool_profile
where regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') = '${inputs.tool.value}'
order by week_start
```

```sql tool_summary
-- Headline numbers for the chosen tool.
with p as (
    select * from tracker.tool_profile
    where regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') = '${inputs.tool.value}'
),
latest as (select max(week_start) as w from p)
select
    any_value(tool) as tool,
    any_value(category) as category,
    coalesce(any_value(subcategory), any_value(category)) as subcategory,
    any_value(role) as role,
    (select attached_to from tracker.tools where slug = '${inputs.tool.value}') as attached_to,
    bool_or(mixed) as mixed,
    max(jump_week) as jump_week,
    avg(downloads) filter (where week_start > (select w from latest) - interval 28 day) as avg_downloads_4wk,
    arg_max(share_pct_all, week_start) filter (where share_pct_all is not null) / 100.0 as share_latest,
    arg_min(share_pct_all, week_start) filter (where share_pct_all is not null) / 100.0 as share_first,
    sum(new_stars) filter (where week_start > (select w from latest) - interval 84 day) as stars_12wk,
    max(new_stars) as max_week_stars,
    arg_max(week_start, new_stars) as max_stars_week
from p
```

```sql headline
-- The chosen tool's latest week: downloads, YoY, QoQ and share, its rank by downloads among its subcategory's
-- choice tools, whether it qualifies as up and coming, and its PyPI and GitHub names for the links.
with t as (
    select * from tracker.tools where slug = '${inputs.tool.value}'
),
last as (
    select * from tracker.tool_profile where tool = (select tool from t) order by week_start desc limit 1
),
peers as (
    select tool, rank() over (order by weekly_downloads desc) as rnk, count(*) over () as n
    from tracker.category_share
    where grain = 'week' and period = (select week from last) and subcategory = (select subcategory from t)
),
uac as (
    select qualifies from tracker.up_and_coming where tool = (select tool from t) and week = (select week from last)
)
select
    l.week,
    l.downloads,
    l.yoy_pct / 100.0 as yoy,
    l.qoq_pct / 100.0 as qoq,
    l.share_pct_all / 100.0 as share,
    (select 'No. ' || rnk || ' of ' || n || ' in ' || (select subcategory from t) from peers where tool = l.tool) as rank_text,
    case (select qualifies from uac) when true then 'qualifies' when false then 'does not qualify'
         else 'is not eligible (dependencies are left out)' end as up_and_coming,
    t.github_repo,
    t.main_package,
    t.packages
from last as l, t
```

<!-- Sentences built from query results wait for them and show placeholder lines until then (LoadingText). -->
{#if tool_summary.ready && tool_summary[0]?.attached_to}

**<Value data={tool_summary} column=tool/>**: <Value data={tool_summary} column=category/>, {tool_summary[0].role === 'add-on' ? 'an add-on' : 'a dependency'} of <Value data={tool_summary} column=attached_to/>. It gets no share; <a href="/market-share">Market share</a> compares it with <Value data={tool_summary} column=attached_to/> (attach rate).

{:else if tool_summary.ready}

**<Value data={tool_summary} column=tool/>**: <Value data={tool_summary} column=category/> › <Value data={tool_summary} column=subcategory/> (role: <Value data={tool_summary} column=role/>). Its rivals are on <a href="/market-share">Market share</a>.

{:else}
<LoadingText lines={1}/>
{/if}

{#if !headline.ready}
<LoadingText lines={1}/>
{:else if headline[0]?.github_repo}

PyPI: <a href="https://pypi.org/project/{headline[0].main_package}/">{headline[0].packages}</a> · GitHub: <a href="https://github.com/{headline[0].github_repo}">{headline[0].github_repo}</a>

{:else if headline[0]}

PyPI: <a href="https://pypi.org/project/{headline[0].main_package}/">{headline[0].packages}</a>

{/if}

{#if headline.ready}
<div class="headline-values">
<BigValue data={headline} value=downloads title="Downloads, latest week" fmt=num0/>
<BigValue data={headline} value=yoy title="Year over year" fmt=pct0/>
<BigValue data={headline} value=qoq title="Quarter over quarter" fmt=pct0/>
<BigValue data={headline} value=share title="Share of its subcategory" fmt=pct1/>
</div>
{:else}
<div class="headline-values loading-values" role="status" aria-label="Loading"><span></span><span></span><span></span><span></span></div>
{/if}

{#if !headline.ready}
<LoadingText/>
{:else if headline[0]?.rank_text}

By downloads in <Value data={headline} column=week/> it ranks <Value data={headline} column=rank_text/>. As up and
coming, it <Value data={headline} column=up_and_coming/>.

{:else if headline[0]}

As up and coming, it <Value data={headline} column=up_and_coming/>.

{/if}

{#if tool_summary[0]?.mixed}

Most of its downloads come from other packages installing it, so its share partly reflects how popular those
packages are. Market share can show its subcategory without such tools ("Leave out").

{/if}

{#if tool_summary[0]?.jump_week}

Its downloads jumped suddenly in <Value data={tool_summary} column=jump_week/> (to at least 5 times the month
before), which usually means another package or a CI setup started installing it. Growth since then is not all
adoption.

{/if}

## Downloads

{#if tool_summary.ready}

Over the last 4 weeks, <Value data={tool_summary} column=tool/> averaged <Value data={tool_summary} column=avg_downloads_4wk fmt=num0/> downloads a week (mirror installers excluded).

{:else}
<LoadingText lines={1}/>
{/if}

```sql downloads_chart
-- Weekly downloads, or the median week of each month (a week belongs to the month containing its Thursday).
select case when '${inputs.downloads_grain}' = 'month' then date_trunc('month', week_start + interval 3 day)
            else week_start end as period_start,
       median(downloads) as downloads
from ${tool_weeks}
group by 1
order by 1
```

<div class="controls section">
<div class="control">
<ButtonGroup name=downloads_grain>
    <ButtonGroupItem valueLabel="Week" value="week" default/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
</ButtonGroup>
</div>
</div>

<LineChart data={downloads_chart} x=period_start y=downloads yFmt=num0 title={inputs.downloads_grain === 'month' ? 'Weekly downloads (median week per month)' : 'Weekly downloads'} echartsOptions={{ ...zoomTime, ...compactAxis }}/>

## Share of its subcategory

{#if !tool_summary.ready}
<LoadingText/>
{:else if tool_summary[0]?.share_latest != null}

Its share of <Value data={tool_summary} column=subcategory/> moved from <Value data={tool_summary} column=share_first fmt=pct1/>
to <Value data={tool_summary} column=share_latest fmt=pct1/> over the period shown.

<LineChart data={tool_weeks} x=week_start y=share yFmt=pct1 title="Share of its subcategory's downloads" echartsOptions={zoomTime}/>

{:else}

Only choice tools with about 1,000 downloads a week or more get a share. Dependencies and add-ons are
compared with their host tool on the <a href="/market-share">Market share</a> page.

{/if}

## Stars

{#if tool_summary.ready}

It gained <Value data={tool_summary} column=stars_12wk fmt=num0/> stars in the last 12 weeks; the busiest week was <Value data={tool_summary} column=max_stars_week fmt="mmm d, yyyy"/> with <Value data={tool_summary} column=max_week_stars fmt=num0/>.

{:else}
<LoadingText lines={1}/>
{/if}

<BarChart data={tool_weeks} x=week_start y=new_stars yFmt=num0 title="New stars per week" echartsOptions={compactAxis}/>
