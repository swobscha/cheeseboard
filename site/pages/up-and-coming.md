---
title: Up and coming
sidebar_position: 5
---

<script>
    import { compactAxis, highlightSeries, logBars, timeChart } from '$lib/chartOptions.js';
    import LoadingText from '$lib/LoadingText.svelte';
</script>

```sql uac_weeks
-- Each week, and whether it is the last week of its month and quarter (weeks belong to the month and quarter
-- containing their Thursday).
with w as (select distinct week, week_start, week_start + interval 3 day as thursday from tracker.up_and_coming)
select week, week_start,
       strftime(thursday, '%Y-%m') != strftime(thursday + interval 7 day, '%Y-%m') as ends_month,
       quarter(thursday) != quarter(thursday + interval 7 day) as ends_quarter
from w
```

Tools that are taking off: their downloads grew at least twice as much as the rest of their category's over the
last year (or they are new since), they are ahead of last year in most recent weeks, and they now have at least
5,000 downloads a week after fewer than 100,000 a year ago. Tools whose downloads jumped suddenly (usually another
package starting to install them) and dependencies are left out; add-ons are in.

```sql uac_categories
-- Categories with at least one qualifying tool in the week shown, with how many qualify.
select category, category || ' (' || count(*) || ')' as label
from tracker.up_and_coming
where qualifies and week = (select week from ${as_of})
group by category
order by category
```

<div class="controls">
<div class="control">
<span class="control-label">Category</span>
<Dropdown data={uac_categories} name=category value=category label=label defaultValue="all">
    <DropdownOption value="all" valueLabel="All categories"/>
</Dropdown>
</div>
<div class="control">
<span class="control-label">Time grain</span>
<ButtonGroup name=grain>
    <ButtonGroupItem valueLabel="Week" value="week" default/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>
</div>
</div>

## Who qualifies

```sql as_of
-- The week shown: the latest week, or the last week of the latest complete month or quarter.
select max(week) as week
from ${uac_weeks}
where case '${inputs.grain}'
          when 'week' then true when 'month' then ends_month else ends_quarter end
```

```sql qualifying
-- Tools that qualify in that week, in the chosen category, fastest-growing first; tools with no downloads a year
-- ago are listed as new.
select tool, category, role, below_floor, median_13wk, median_13wk_year_ago, ratio, category_ratio,
       ratio_vs_category, weeks_beating_year_ago,
       case when median_13wk_year_ago = 0 then 'new' else 'growing' end as kind,
       count(*) over () as tools,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from tracker.up_and_coming
where qualifies and week = (select week from ${as_of})
  and ('${inputs.category.value}' = 'all' or category = '${inputs.category.value}')
order by median_13wk_year_ago = 0, ratio_vs_category desc, median_13wk desc
```

```sql top_growing
-- The 20 qualifying tools growing fastest against their category.
select * from ${qualifying} where kind = 'growing' order by ratio_vs_category desc limit 20
```

```sql scope
-- Wording for the chosen category.
select case when '${inputs.category.value}' = 'all' then 'across all categories'
            else 'in ' || '${inputs.category.value}' end as scope
```

<!-- Sentences built from query results wait for them and show placeholder lines until then (LoadingText). -->
{#if as_of.ready && qualifying.ready && scope.ready}

As of <Value data={as_of} column=week/>, <Value data={qualifying} column=tools/> tools qualify <Value data={scope} column=scope/>.

{:else}
<LoadingText lines={1}/>
{/if}

{#if top_growing.ready && top_growing.length === 0}

All of them are new: nothing was downloaded a year ago, so there is no growth to compare.

{:else}

{#if top_growing.ready}

The fastest against its category is **<Value data={top_growing} column=tool/>**: its median week over the last 13
weeks is <Value data={top_growing} column=ratio fmt='[<10]0.0;#,##0'/> times the same 13 weeks a year earlier, while the rest of
its category (<Value data={top_growing} column=category/>) grew <Value data={top_growing} column=category_ratio fmt='[<10]0.0;#,##0'/> times.

{:else}
<LoadingText/>
{/if}

<BarChart data={top_growing} x=tool y=ratio_vs_category swapXY=true sort=false labels=true echartsOptions={logBars} yFmt='[<10]0.0"×";#,##0"×"' chartAreaHeight=420 title="Growth vs the rest of the category (times, log scale), top 20"/>

{/if}

<DataTable data={qualifying} link=link search=true rows=20>
    <Column id=tool/>
    <Column id=category/>
    <Column id=kind title="Status"/>
    <Column id=median_13wk title="Weekly now" fmt=num0/>
    <Column id=median_13wk_year_ago title="A year ago" fmt=num0/>
    <Column id=ratio title="Growth (×)" fmt='[<10]0.0;#,##0'/>
    <Column id=ratio_vs_category title="Vs category (×)" fmt='[<10]0.0;#,##0'/>
    <Column id=weeks_beating_year_ago title="Weeks ahead (of 13)"/>
</DataTable>

"Weekly now" and "A year ago" are median weekly downloads over the last 13 weeks and the same 13 weeks a year
earlier. "Vs category" is the tool's growth divided by the rest of its category's.

## Downloads over time

```sql top5_over_time
-- Median weekly downloads per period for the 5 qualifying tools growing fastest against their category.
with top5 as (select tool from ${top_growing} order by ratio_vs_category desc limit 5),
w as (
    select tool, downloads, week_start + interval 3 day as thursday, week
    from tracker.tool_profile
    where tool in (select tool from top5)
)
select tool,
       case '${inputs.grain}'
           when 'week' then week
           when 'month' then strftime(thursday, '%Y-%m')
           else strftime(thursday, '%Y') || '-Q' || quarter(thursday) end as period,
       -- The same date for every tool (the period's start), so the lines share x values and don't break.
       min(case '${inputs.grain}'
               when 'week' then thursday - interval 3 day
               when 'month' then date_trunc('month', thursday)
               else date_trunc('quarter', thursday) end) as period_start,
       median(downloads) as weekly_downloads
from w
group by 1, 2
order by period_start
```

<LineChart data={top5_over_time} x=period_start y=weekly_downloads series=tool yFmt=num0 chartAreaHeight=320 title="Weekly downloads (median per period), 5 fastest-growing qualifying tools" echartsOptions={{ ...timeChart('num'), ...compactAxis }} seriesOptions={highlightSeries}/>

<Details title="Notes and caveats">

- **The rules:** the tool's growth (median of the last 13 weeks against the same 13 weeks a year earlier) is at least
  2 times the rest of its category's growth (or nothing was downloaded a year ago), at least 9 of those 13 weeks beat
  their own week a year earlier, the median is at least 5,000 downloads a week, the year-ago median was under
  100,000, and downloads didn't jump suddenly in the last 65 weeks.
- **Why the size limits:** a tool with 100,000+ downloads a week a year ago was already established (FastAPI and
  pydantic-settings qualified before the limit), and under 5,000 a week a tool hasn't taken off yet. Below-floor
  tools are still tracked and show up once they pass 5,000.
- **Sudden jumps:** when a tool's 4-week median jumps to at least 5 times the 4 weeks before (from at least 10,000 a
  week), another package or a CI setup has usually started installing it, as with pytest-json-ctrf (about 14,000
  to a million a week within a month, and 30 million since). That isn't adoption, so those tools are left out.
- **Why against the category:** tracked downloads roughly doubled in a year, so a fixed "2 times a year ago" caught
  about half of all tools. Category growth differs a lot (about 2 times in ML, over 4 times in AI/LLM SDKs).
- **The rest of the category** is the other choice and add-on tools' medians summed, so the large tools set the pace.
- **Medians and the 9-of-13 rule** keep a single spike week from qualifying a tool.
- **Weeks without downloads count as 0**, so a tool published in the last year qualifies as new.
- **The category picker** lists only categories with a qualifying tool in the week shown, with how many; it filters
  the chart, the table and the downloads-over-time chart.
- **At month and quarter grain** the list is as of the last week of the latest complete month or quarter.
- **Year-ago downloads are adjusted estimates** (before PyPI's counting change on 24 Aug 2026), with a typical error
  of 7-13% per tool: small next to the growth required, but borderline cases near the threshold can be wrong.
- **Downloads aren't users.** A tool newly added to a popular package's dependencies can double overnight.

</Details>
