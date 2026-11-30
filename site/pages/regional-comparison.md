---
title: Regional comparison
sidebar_position: 3
---

<script>
    import { highlightSeries, sortedTooltip, timeChart } from '$lib/chartOptions.js';
    import LoadingText from '$lib/LoadingText.svelte';
    // Category then subcategory: when the category changes, the subcategory picker is rebuilt (see {#key} below) with
    // the new category's largest subcategory as its default. Evidence would restore the old choice into the rebuilt
    // picker, so it is forgotten here first: edited in place in inputs_store (Evidence's page input store), since
    // update() would replace Evidence's inputs object with a plain copy.
    let lastCategory;
    $: if (browser && inputs.category?.value !== lastCategory) {
        const saved = get(inputs_store).subcategory;
        if (lastCategory !== undefined && saved) saved.rawValues = [];
        lastCategory = inputs.category?.value;
    }
</script>

```sql regions_a
-- Countries to compare: Canada first, then the others by downloads.
select region_code, region_name,
       case region_code when 'CA' then 0 else 1 end as region_order,
       downloads
from tracker.regions
where region_code != 'WORLD' and not starts_with(region_code, 'REST_')
order by region_order, downloads desc
```

```sql regions_b
-- What to compare it with: the rest of the world (the default), or any other country.
select 'REST' as region_code, 'Rest of the world' as region_name, 0 as region_order, null as downloads
union all
select region_code, region_name, 1, downloads from ${regions_a} where region_code != '${inputs.region_a.value}'
order by region_order, downloads desc
```

```sql pair
-- The two regions compared. "Rest of the world" is World minus the first country, so the two never overlap.
with c as (
    select '${inputs.region_a.value}' as a_code,
           case when '${inputs.region_b.value}' in ('REST', '${inputs.region_a.value}')
                then 'REST_${inputs.region_a.value}' else '${inputs.region_b.value}' end as b_code
)
select a_code, b_code,
       (select region_name from tracker.regions where region_code = a_code) as a_title,
       coalesce((select region_name from tracker.regions
                 where region_code = b_code and not starts_with(b_code, 'REST_')), 'the rest of the world') as b_label,
       coalesce((select region_name from tracker.regions
                 where region_code = b_code and not starts_with(b_code, 'REST_')), 'Rest of the world') as b_title
from c
```

```sql region_totals
-- Each chosen region's share of all tracked downloads over the last 8 weeks.
select sum(weekly_downloads) filter (where region_code = '${inputs.region_a.value}')
       / sum(weekly_downloads) filter (where region_code = 'WORLD') as a_pct,
       sum(weekly_downloads) filter (where region_code = (select b_code from ${pair}))
       / sum(weekly_downloads) filter (where region_code = 'WORLD') as b_pct
from tracker.country_share
where grain = 'week'
  -- Constant region codes (not a subquery), so DuckDB reads only these regions' parts of the file.
  and region_code in ('${inputs.region_a.value}', 'WORLD',
                      case when '${inputs.region_b.value}' in ('REST', '${inputs.region_a.value}')
                           then 'REST_${inputs.region_a.value}' else '${inputs.region_b.value}' end)
  -- The latest week, from the much smaller tool_profile (both end on the same week).
  and period_start > (select max(week_start) from tracker.tool_profile) - interval 56 day
```

Compare each tool's share of its subcategory in one region with its share in another, for example Canada with the
rest of the world, or the United States with Japan.

<div class="controls">
<div class="control">
<span class="control-label">Compare</span>
<Dropdown data={regions_a} name=region_a value=region_code label=region_name order=region_order defaultValue="CA"/>
</div>
<div class="control">
<span class="control-label">With</span>
<Dropdown data={regions_b} name=region_b value=region_code label=region_name order=region_order defaultValue="REST"/>
</div>
<div class="control">
<span class="control-label">Time grain</span>
<ButtonGroup name=grain>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month" default/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>
</div>
<div class="control">
<span class="control-label">Tools mostly installed by other packages</span>
<ButtonGroup name=mixed>
    <ButtonGroupItem valueLabel="Include" value="in" default/>
    <ButtonGroupItem valueLabel="Leave out" value="out"/>
</ButtonGroup>
</div>
</div>

```sql shares
-- Both regions' shares at the chosen grain, with tools mostly installed by other packages unless left out.
select region_code, tool, category, subcategory, period, period_start, is_complete, weekly_downloads,
       case when '${inputs.mixed}' = 'in' then share_pct_all else share_pct end as share_pct
from tracker.country_share
-- The second region is written out as a constant (the same rule as in pair), not a subquery, so DuckDB reads only
-- the two regions' parts of the file instead of all 2.8 million rows.
where region_code in ('${inputs.region_a.value}',
                      case when '${inputs.region_b.value}' in ('REST', '${inputs.region_a.value}')
                           then 'REST_${inputs.region_a.value}' else '${inputs.region_b.value}' end)
  and grain = '${inputs.grain}' and ('${inputs.mixed}' = 'in' or not mixed)
```

<!-- Sentences built from query results wait for them and show placeholder lines until then (LoadingText). -->
{#if region_totals.ready && pair.ready}

{inputs.region_a.label} accounts for <Value data={region_totals} column=a_pct fmt=pct1/> of all downloads of the
tracked tools and {pair[0]?.b_label} for <Value data={region_totals} column=b_pct fmt=pct1/> (last 8 weeks).

{:else}
<LoadingText/>
{/if}

## Where they differ most

```sql standout
-- Tools whose share differs most between the two regions, across all subcategories: the median over the last 8
-- weeks at week grain, otherwise the latest complete month or quarter.
with s as (
    select * from ${shares}
),
periods as (
    select period, row_number() over (order by period desc) as n
    from (select distinct period from s where is_complete)
)
select tool, subcategory,
       median(share_pct) filter (where region_code = '${inputs.region_a.value}') / 100.0 as a_share,
       median(share_pct) filter (where region_code = (select b_code from ${pair})) / 100.0 as b_share,
       median(share_pct) filter (where region_code = '${inputs.region_a.value}')
         - median(share_pct) filter (where region_code = (select b_code from ${pair})) as diff_pts,
       median(weekly_downloads) filter (where region_code = '${inputs.region_a.value}') as a_weekly,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from s
where period in (select period from periods
                 where n <= case '${inputs.grain}'
                                when 'week' then 8 else 1 end)
group by tool, subcategory
having count(*) filter (where region_code = '${inputs.region_a.value}') > 0
   and count(*) filter (where region_code = (select b_code from ${pair})) > 0
   -- Tools with a few hundred downloads a week in a region swing on a single build system.
   and median(weekly_downloads) filter (where region_code = '${inputs.region_a.value}') >= 1000
   and median(weekly_downloads) filter (where region_code = (select b_code from ${pair})) >= 1000
order by abs(diff_pts) desc
limit 15
```

{#if standout.ready && pair.ready}

The biggest difference is **<Value data={standout} column=tool/>**: it has <Value data={standout} column=a_share fmt=pct1/>
of its subcategory (<Value data={standout} column=subcategory/>) in {inputs.region_a.label}, against
the <Value data={standout} column=b_share fmt=pct1/> it has in {pair[0]?.b_label}.

{:else}
<LoadingText/>
{/if}

<DataTable data={standout} link=link rows=15>
    <Column id=tool/>
    <Column id=subcategory/>
    <Column id=a_share title={inputs.region_a.label} fmt=pct1/>
    <Column id=b_share title={pair[0]?.b_title ?? ''} fmt=pct1/>
    <Column id=diff_pts title="Gap (points)" fmt='+0.0;-0.0' contentType=delta/>
    <Column id=a_weekly title="Weekly, {inputs.region_a.label}" fmt=num0/>
</DataTable>

## Leaders

```sql leaders
-- The leading tool of each subcategory in each region, in the latest complete period; different leaders first.
with s as (
    select * from ${shares}
),
latest as (
    select * from s where period = (select max(period) from s where is_complete)
)
select category, subcategory,
       arg_max(tool, share_pct) filter (where region_code = '${inputs.region_a.value}') as a_leader,
       max(share_pct) filter (where region_code = '${inputs.region_a.value}') / 100.0 as a_share,
       arg_max(tool, share_pct) filter (where region_code = (select b_code from ${pair})) as b_leader,
       max(share_pct) filter (where region_code = (select b_code from ${pair})) / 100.0 as b_share
from latest
group by category, subcategory
order by a_leader = b_leader, category, subcategory
```

The leading tool of each subcategory in both regions. Subcategories with different leaders come first.

<DataTable data={leaders} search=true rows=15>
    <Column id=category/>
    <Column id=subcategory/>
    <Column id=a_leader title="Leader, {inputs.region_a.label}"/>
    <Column id=a_share title="Share" fmt=pct1/>
    <Column id=b_leader title="Leader, {pair[0]?.b_title ?? ''}"/>
    <Column id=b_share title="Share" fmt=pct1/>
</DataTable>

## One subcategory

```sql categories
-- Categories with a market share.
select distinct category from tracker.category_share order by category
```

```sql subcategories
-- The chosen category's subcategories, largest by downloads first.
select subcategory, sum(weekly_downloads) as downloads
from tracker.category_share
where category = '${inputs.category.value}' and grain = 'quarter'
group by subcategory
order by downloads desc
```

```sql largest_subcategory
-- Each category's largest subcategory by downloads: the subcategory picker's default. It uses no input, so it is
-- ready as soon as the page loads.
select category, arg_max(subcategory, downloads) as subcategory
from (select category, subcategory, sum(weekly_downloads) as downloads
      from tracker.category_share where grain = 'quarter' group by all)
group by category
```

<div class="controls section">
<div class="control">
<span class="control-label">Category</span>
<Dropdown data={categories} name=category value=category defaultValue="testing"/>
</div>
<div class="control">
<span class="control-label">Subcategory</span>
<!-- Rebuilt when the category changes, starting on its largest subcategory (see the script at the top). -->
{#key inputs.category.value}
<Dropdown data={subcategories} name=subcategory value=subcategory order="downloads desc" defaultValue={largest_subcategory.find((r) => r.category === inputs.category.value)?.subcategory ?? 'test runners'}/>
{/key}
</div>
<div class="control">
<span class="control-label">Chart</span>
<ButtonGroup name=compare_chart>
    <ButtonGroupItem valueLabel="Side by side" value="bar" default/>
    <ButtonGroupItem valueLabel="Pie ({inputs.region_a.label})" value="pie"/>
</ButtonGroup>
</div>
</div>

```sql compare
-- Shares in both regions for the subcategory in the latest complete period: the 10 largest tools (by their larger
-- share of the two regions), the rest grouped as Other, as are tools under 1% in both.
with s as (
    select * from ${shares} where subcategory = '${inputs.subcategory.value}'
),
latest as (
    select * from s where period = (select max(period) from s where is_complete)
),
ranked as (
    select tool, max(share_pct) as top_share from latest group by tool
),
small as (
    select tool from ranked
    where top_share < 1 or tool not in (select tool from ranked order by top_share desc limit 10)
)
select case when tool in (select tool from small) then 'Other (under 1%)' else tool end as name,
       case region_code when '${inputs.region_a.value}' then (select a_title from ${pair})
                        else (select b_title from ${pair}) end as region,
       sum(share_pct) / 100.0 as share,
       any_value(period) as period
from latest
group by 1, 2
order by name like 'Other%', max(share) over (partition by name) desc
```

```sql a_single
-- The first region's shares in the subcategory in the latest complete period, for the pie; tools under 1% are Other.
with s as (
    select * from ${shares}
    where region_code = '${inputs.region_a.value}' and subcategory = '${inputs.subcategory.value}'
)
select case when share_pct < 1 then 'Other (under 1%)' else tool end as name, sum(share_pct) as value
from s
where period = (select max(period) from s where is_complete)
group by 1
order by name like 'Other%', value desc
```

{#if inputs.compare_chart === 'pie'}
<ECharts height="420px" config={{
    tooltip: { formatter: (p) => p.name + ': ' + p.value.toFixed(1) + '%' },
    series: [{ type: 'pie', radius: ['35%', '70%'], data: [...a_single].map((r) => ({ name: r.name, value: r.value })) }]
}}/>
{:else}
<BarChart data={compare} x=name y=share series=region type=grouped swapXY=true echartsOptions={sortedTooltip('pct', true)} yFmt=pct0 sort=false chartAreaHeight=420 title="Share of {inputs.subcategory.value} downloads, {inputs.region_a.label} vs {pair[0]?.b_title ?? ''}, {compare[0]?.period ?? ''}"/>
{/if}

```sql gap_over_time
-- The gap between the two regions over time, for the subcategory's 5 largest tools in the first region. Each
-- region's share is a rolling median of 3 periods first, so one busy build system doesn't swing the line.
with s as (
    select * from ${shares} where subcategory = '${inputs.subcategory.value}'
),
top5 as (
    select tool from s where region_code = '${inputs.region_a.value}'
    group by tool order by sum(weekly_downloads) desc limit 5
),
smoothed as (
    select region_code, tool, period_start,
           median(share_pct) over (partition by region_code, tool order by period_start
                                   rows between 2 preceding and current row) as share_pct
    from s
    where tool in (select tool from top5)
)
select period_start, tool,
       max(share_pct) filter (where region_code = '${inputs.region_a.value}')
         - max(share_pct) filter (where region_code = (select b_code from ${pair})) as gap_pts
from smoothed
group by all
having count(*) = 2
order by period_start
```

<LineChart data={gap_over_time} x=period_start y=gap_pts series=tool yFmt='+0.0;-0.0' chartAreaHeight=300 title="Gap in points: {inputs.region_a.label} minus {pair[0]?.b_title ?? ''} (5 largest tools in {inputs.region_a.label}, 3-period rolling median)" echartsOptions={timeChart('pts')} seriesOptions={highlightSeries}/>

<Details title="Notes and caveats">

- **Country comes from the download's IP address**, so CI runners and cloud servers count where their data centre
  is. Singapore, Ireland and the Netherlands rank high because of cloud regions; developers' installs on US cloud
  runners count as US.
- **Regions:** Canada and the 10 countries with the most tracked downloads. Each can be compared with the rest of
  the world (World minus that country; the default) or with another country, so the two sides never overlap. A
  large country compared with World would mostly be compared with itself (the US is 75% of downloads).
- **Small regions swing more.** Canada is about 1% of downloads, and a few busy build systems can move its shares
  a lot, which is why the week view uses the median of the last 8 weeks. Month or quarter grain suits small
  countries best. Example: in January 2026 Canadian downloads of DuckDB, Narwhals and Polars ran at about 50 times
  normal for five weeks, together, which looks like one CI pipeline, and briefly cut pandas' Canadian share.
- **"Where they differ most"** only lists tools with at least 1,000 downloads a week in both regions; below that,
  one build system decides the share. The gap chart smooths each region's share with a rolling median of 3
  periods for the same reason.
- **Shares are within a subcategory** (tools that do the same job), and include tools mostly installed by other
  packages unless left out; see the notes on the Market share page.
- **At month and quarter grain** shares are ratios of median weekly downloads over the latest complete period.
- **"Other"** groups tools under 1%; the side-by-side chart shows the 10 largest tools and groups the rest. Tables
  list every tool.
- **Before 24 Aug 2026** country downloads are adjusted with the package's overall factor, which is less exact
  than the per-installer adjustment of the world totals.

</Details>
