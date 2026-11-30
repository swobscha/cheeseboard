---
title: Tool profiles
sidebar_position: 7
---

<script>
    import { zoomTime } from '$lib/chartOptions.js';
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
-- The chosen tool's weekly rows. Tools mostly installed by other packages have no default share, so they show their
-- share with those tools included.
select *, coalesce(share_pct, share_pct_all) / 100.0 as share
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
    bool_or(mixed) as mixed,
    max(jump_week) as jump_week,
    avg(downloads) filter (where week_start > (select w from latest) - interval 28 day) as avg_downloads_4wk,
    arg_max(coalesce(share_pct, share_pct_all), week_start) filter (where share_pct_all is not null) / 100.0 as share_latest,
    arg_min(coalesce(share_pct, share_pct_all), week_start) filter (where share_pct_all is not null) / 100.0 as share_first,
    sum(new_stars) filter (where week_start > (select w from latest) - interval 84 day) as stars_12wk,
    max(new_stars) as max_week_stars,
    arg_max(week_start, new_stars) as max_stars_week
from p
```

```sql lead_lag
-- The chosen tool's stars-vs-downloads result, if it was tested.
select * from tracker.lead_lag
where regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') = '${inputs.tool.value}'
```

**<Value data={tool_summary} column=tool/>**: <Value data={tool_summary} column=category/> › <Value data={tool_summary} column=subcategory/> (role: <Value data={tool_summary} column=role/>). Its rivals are on <a href="/market-share">Market share</a>.

{#if tool_summary[0]?.mixed}

Most of its downloads come from other packages installing it, so Market share leaves it out by default; the share
below is among all tools in its subcategory, these included.

{/if}

{#if tool_summary[0]?.jump_week}

Its downloads jumped suddenly in <Value data={tool_summary} column=jump_week/> (to at least 5 times the month
before), which usually means another package or a CI setup started installing it. Growth since then is not all
adoption.

{/if}

## Downloads

Over the last 4 weeks, <Value data={tool_summary} column=tool/> averaged <Value data={tool_summary} column=avg_downloads_4wk fmt=num0/> downloads a week (mirror installers excluded).

<LineChart data={tool_weeks} x=week_start y=downloads yFmt=num0 title="Weekly downloads" echartsOptions={zoomTime}/>

## Share of its subcategory

{#if tool_summary[0]?.share_latest != null}

Its share of <Value data={tool_summary} column=subcategory/> moved from <Value data={tool_summary} column=share_first fmt=pct1/>
to <Value data={tool_summary} column=share_latest fmt=pct1/> over the period shown.

<LineChart data={tool_weeks} x=week_start y=share yFmt=pct1 title="Share of its subcategory's downloads" echartsOptions={zoomTime}/>

{:else}

Only choice tools with about 1,000 downloads a week or more get a category share. Dependencies and add-ons are
compared with their host tool on the <a href="/market-share">Market share</a> page.

{/if}

## Stars

It gained <Value data={tool_summary} column=stars_12wk fmt=num0/> stars in the last 12 weeks; the busiest week was <Value data={tool_summary} column=max_stars_week fmt="mmm d, yyyy"/> with <Value data={tool_summary} column=max_week_stars fmt=num0/>.

<BarChart data={tool_weeks} x=week_start y=new_stars title="New stars per week"/>

{#if lead_lag.length > 0}

Stars lined up best with download changes at a lag of **<Value data={lead_lag} column=best_lag_weeks/> weeks**
(correlation <Value data={lead_lag} column=best_correlation fmt=num2/>, permutation p = <Value data={lead_lag} column=p_value fmt=num4/>;
{lead_lag[0].passes ? 'passes' : "doesn't pass"} the significance checks). See <a href="/stars-vs-downloads">Stars vs downloads</a>.

{/if}
