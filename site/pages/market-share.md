---
title: Market share
sidebar_position: 2
---

<script>
    import { highlightArea, highlightSeries, timeChart } from '$lib/chartOptions.js';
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

```sql regions
-- World first, then Canada, then the top-10 countries by downloads.
select region_code, region_name,
       case region_code when 'WORLD' then 0 when 'CA' then 1 else 2 end as region_order,
       downloads
from tracker.regions
where not starts_with(region_code, 'REST_')
order by region_order, downloads desc
```

How downloads split between tools that do the same job, for example test runners or dataframe libraries.
Dependencies and add-ons are left out of the shares and get their own tables at the bottom.

<div class="controls">
<div class="control">
<span class="control-label">Category</span>
<Dropdown data={categories} name=category value=category defaultValue="dataframes"/>
</div>
<div class="control">
<span class="control-label">Subcategory</span>
<!-- Rebuilt when the category changes, starting on its largest subcategory (see the script at the top). -->
{#key inputs.category.value}
<Dropdown data={subcategories} name=subcategory value=subcategory order="downloads desc" defaultValue={largest_subcategory.find((r) => r.category === inputs.category.value)?.subcategory ?? 'dataframe libraries'}/>
{/key}
</div>
<div class="control">
<span class="control-label">Region</span>
<Dropdown data={regions} name=region value=region_code label=region_name order=region_order defaultValue="WORLD"/>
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

```sql left_out
-- Tools in the subcategory that are mostly installed by other packages, listed when they are left out.
select string_agg(tool || ' (' || format('{:,}', round(weekly_downloads)::bigint) || ' a week)', ', '
                  order by weekly_downloads desc) as tools
from tracker.category_share
where subcategory = '${inputs.subcategory.value}' and mixed and '${inputs.mixed}' = 'out'
  and grain = 'month' and period = (select max(period) from tracker.category_share where grain = 'month' and is_complete)
```

{#if left_out[0]?.tools}

Left out as mostly installed by other packages: <Value data={left_out} column=tools/>.

{/if}

## Share over time

```sql share_over_time
-- The subcategory's shares per period in the chosen region; tools under 1% over the whole window are grouped as
-- Other.
with s as (
    select tool, period_start, weekly_downloads,
           case when '${inputs.mixed}' = 'in' then share_pct_all else share_pct end as share_pct
    from tracker.country_share
    where region_code = '${inputs.region.value}' and subcategory = '${inputs.subcategory.value}'
      and grain = '${inputs.grain}' and ('${inputs.mixed}' = 'in' or not mixed)
),
window_share as (
    select tool, sum(weekly_downloads) / sum(sum(weekly_downloads)) over () as share
    from s
    group by tool
)
select period_start, case when w.share < 0.01 then 'Other (under 1%)' else tool end as tool,
       sum(weekly_downloads) as downloads, sum(share_pct) / 100.0 as share
from s
join window_share as w using (tool)
group by all
order by period_start, downloads desc
```

<div class="controls section">
<div class="control">
<ButtonGroup name=share_chart>
    <ButtonGroupItem valueLabel="Line" value="line" default/>
    <ButtonGroupItem valueLabel="Stacked area" value="area"/>
</ButtonGroup>
</div>
</div>

{#if inputs.share_chart === 'area'}
<AreaChart data={share_over_time} x=period_start y=downloads series=tool type=stacked100 yFmt=pct0 chartAreaHeight=380 title="Share of {inputs.subcategory.value} downloads, {inputs.region.label}" echartsOptions={timeChart('pct')} seriesOptions={highlightArea}/>
{:else}
<LineChart data={share_over_time} x=period_start y=share series=tool yFmt=pct0 chartAreaHeight=380 title="Share of {inputs.subcategory.value} downloads, {inputs.region.label}" echartsOptions={timeChart('pct')} seriesOptions={highlightSeries}/>
{/if}

## Share in one period

```sql single_period
-- The latest complete period at the chosen grain.
select max(period) as period
from tracker.country_share
where region_code = '${inputs.region.value}' and subcategory = '${inputs.subcategory.value}'
  and grain = '${inputs.grain}' and is_complete
```

```sql single_share
-- Shares in that period; tools under 1% are grouped as Other.
with s as (
    select tool, case when '${inputs.mixed}' = 'in' then share_pct_all else share_pct end as share_pct
    from tracker.country_share
    where region_code = '${inputs.region.value}' and subcategory = '${inputs.subcategory.value}'
      and grain = '${inputs.grain}' and ('${inputs.mixed}' = 'in' or not mixed)
      and period = (select period from ${single_period})
)
select case when share_pct < 1 then 'Other (under 1%)' else tool end as name,
       sum(share_pct) / 100.0 as share, sum(share_pct) as value
from s
group by 1
order by name like 'Other%', share desc
```

{#if single_period.ready && single_share.ready}

The leader in {inputs.subcategory.value} in <Value data={single_period} column=period/> is **<Value data={single_share} column=name/>**,
with <Value data={single_share} column=share fmt=pct1/> of the subcategory's downloads in {inputs.region.label}.

{:else}
<LoadingText/>
{/if}

<div class="controls section">
<div class="control">
<ButtonGroup name=single_chart>
    <ButtonGroupItem valueLabel="Bar" value="bar" default/>
    <ButtonGroupItem valueLabel="Pie" value="pie"/>
</ButtonGroup>
</div>
</div>

{#if inputs.single_chart === 'pie'}
<ECharts height="420px" config={{
    tooltip: { formatter: (p) => p.name + ': ' + p.value.toFixed(1) + '%' },
    series: [{ type: 'pie', radius: ['35%', '70%'], data: [...single_share].map((r) => ({ name: r.name, value: r.value })) }]
}}/>
{:else}
<BarChart data={single_share} x=name y=share swapXY=true yFmt=pct1 sort=false chartAreaHeight=380 title="Share of {inputs.subcategory.value} downloads, {inputs.region.label}"/>
{/if}

## Ranking

```sql ranking_period
-- The latest complete period at the chosen grain.
select max(period) as period
from tracker.country_share
where region_code = '${inputs.region.value}'
  and grain = '${inputs.grain}' and is_complete
```

```sql ranking
-- Every choice tool in the subcategory, with worldwide YoY and QoQ as of the period's last week.
with momentum as (
    select tool, arg_max(yoy_pct, week) as yoy_pct, arg_max(qoq_pct, week) as qoq_pct
    from tracker.momentum
    where case '${inputs.grain}'
              when 'week' then week
              when 'month' then strftime(week_start + interval 3 day, '%Y-%m')
              else strftime(week_start + interval 3 day, '%Y') || '-Q' || quarter(week_start + interval 3 day) end
          = (select period from ${ranking_period})
    group by tool
)
select s.tool,
       case when '${inputs.mixed}' = 'in' then s.share_pct_all else s.share_pct end / 100.0 as share,
       s.weekly_downloads, m.yoy_pct / 100.0 as yoy, m.qoq_pct / 100.0 as qoq, count(*) over () as tools,
       '/tools?tool=' || regexp_replace(lower(s.tool), '[^a-z0-9]+', '-', 'g') as link
from tracker.country_share as s
left join momentum as m using (tool)
where s.region_code = '${inputs.region.value}' and s.subcategory = '${inputs.subcategory.value}'
  and s.grain = '${inputs.grain}' and ('${inputs.mixed}' = 'in' or not s.mixed)
  and s.period = (select period from ${ranking_period})
order by share desc
```

{#if ranking.ready && ranking_period.ready}

All <Value data={ranking} column=tools/> tools in {inputs.subcategory.value} in {inputs.region.label}, in <Value data={ranking_period} column=period/>.
YoY and QoQ are worldwide.

{:else}
<LoadingText/>
{/if}

<DataTable data={ranking} link=link search=true rows=20>
    <Column id=tool/>
    <Column id=share title="Share" fmt=pct1/>
    <Column id=weekly_downloads title="Weekly downloads" fmt=num0/>
    <Column id=yoy title="YoY" fmt=pct0 contentType=delta/>
    <Column id=qoq title="QoQ" fmt=pct0 contentType=delta/>
</DataTable>

## Dependencies and add-ons

```sql attach
-- Dependencies and add-ons in the subcategory's category, worldwide, in the latest complete period: downloads
-- relative to the host tool.
select tool, role, attached_to, weekly_downloads, host_weekly_downloads, attach_ratio,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from tracker.attach_ratio
where category = '${inputs.category.value}'
  and grain = '${inputs.grain}'
  and period = (select max(period) from tracker.attach_ratio
                where grain = '${inputs.grain}' and is_complete)
order by weekly_downloads desc
```

```sql dependencies
-- Dependencies only.
select * from ${attach} where role = 'dependency'
```

```sql addons
-- Add-ons only.
select * from ${attach} where role = 'add-on'
```

Worldwide, for the whole category. The attach rate is the tool's downloads as a % of its host's: near 100% means
nearly every install of the host brings it; above 100% means other packages pull it in too.

### Dependencies

Mostly installed because another tool needs them.

<DataTable data={dependencies} link=link rows=all>
    <Column id=tool/>
    <Column id=attached_to title="Host tool"/>
    <Column id=weekly_downloads title="Weekly downloads" fmt=num0/>
    <Column id=attach_ratio title="Attach rate" fmt='0.0#%'/>
</DataTable>

### Add-ons

Extend one tool.

<DataTable data={addons} link=link rows=all>
    <Column id=tool/>
    <Column id=attached_to title="Host tool"/>
    <Column id=weekly_downloads title="Weekly downloads" fmt=num0/>
    <Column id=attach_ratio title="Attach rate" fmt='0.0#%'/>
</DataTable>

<Details title="Notes and caveats">

- **Shares are within a subcategory**, so they only compare tools that do the same job: pytest against other test
  runners, not against Faker or Playwright. Shares are of the tracked tools, not the whole ecosystem; tools with
  under about 1,000 downloads a week are left out.
- **Tools mostly installed by other packages** (PyArrow, attrs, colorama, tqdm and others marked in the tool list)
  are included by default: an install pulled in by another package is still part of the market. That counts the
  pulling package's popularity too (tqdm's progress-bar share is largely Hugging Face installs; pandas falls from
  about 83% to 54% of dataframe libraries because PyArrow comes with it), so "Leave out" shows the split among tools
  people pick directly. Every popular tool gets some of its downloads this way; these are the ones where it is most
  of them.
- **At month and quarter grain** a tool's value is its median weekly downloads over the period, and shares are
  ratios of those medians, so one busy week barely moves them and they still add up to 100%.
- **The single-period chart and the ranking** show the latest complete period; the current month or quarter is
  left out until all its weeks are in.
- **"Other"** groups tools under 1% (over the window shown for the over-time chart, in the period shown for the
  single-period chart). The ranking still lists every tool.
- **Dependencies** can have a host in another category: Narwhals, a dataframe compatibility layer, is mostly
  installed by Plotly, Altair and other plotting libraries.
- **Regions** come from the downloading IP address, so CI runners and cloud servers count where they run. Smaller
  countries have far fewer downloads, so a few busy build systems can move their shares a lot.
- **Before 24 Aug 2026** downloads are adjusted estimates (see Methodology on the Overview page).

</Details>
