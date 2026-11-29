---
title: Canada
sidebar_position: 3
---

```sql comparison_regions
-- Regions Canada can be compared with: World excluding Canada first, then World, then the top-10 countries.
select region_code, region_name,
       case region_code when 'WORLD_EX_CA' then 0 when 'WORLD' then 1 else 2 end as region_order,
       sum(weekly_downloads) as downloads
from tracker.country_share
where grain = 'quarter' and region_code != 'CA'
group by all
order by region_order, downloads desc
```

```sql ca_total
-- Canada's share of all tracked downloads over the last 8 weeks.
select sum(weekly_downloads) filter (where region_code = 'CA')
       / sum(weekly_downloads) filter (where region_code = 'WORLD') as ca_pct
from tracker.country_share
where grain = 'week'
  and period_start > (select max(period_start) from tracker.country_share where grain = 'week') - interval 56 day
```

Downloads from Canada are <Value data={ca_total} column=ca_pct fmt=pct2/> of all downloads of the tracked tools.
This page compares each tool's share of its category in Canada with its share elsewhere.

<ButtonGroup name=grain title="Time grain for this page">
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month" default/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

## Where Canada stands out

```sql standout
-- Tools whose share in Canada differs most from the comparison region, across all categories: the median over
-- the last 8 weeks at week grain, otherwise the latest complete month or quarter.
with s as (
    select * from tracker.country_share
    where region_code in ('CA', '${inputs.vs_standout.value}')
      and grain = coalesce(nullif('${inputs.g_standout}', 'page'), '${inputs.grain}')
),
periods as (
    select period, row_number() over (order by period desc) as n
    from (select distinct period from s where is_complete)
)
select tool, category,
       median(share_pct) filter (where region_code = 'CA') / 100.0 as ca_share,
       median(share_pct) filter (where region_code != 'CA') / 100.0 as vs_share,
       median(share_pct) filter (where region_code = 'CA')
         - median(share_pct) filter (where region_code != 'CA') as diff_pts,
       median(weekly_downloads) filter (where region_code = 'CA') as ca_weekly,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from s
where period in (select period from periods
                 where n <= case coalesce(nullif('${inputs.g_standout}', 'page'), '${inputs.grain}')
                                when 'week' then 8 else 1 end)
group by tool, category
having count(*) filter (where region_code = 'CA') > 0 and count(*) filter (where region_code != 'CA') > 0
order by abs(diff_pts) desc
limit 15
```

<Dropdown data={comparison_regions} name=vs_standout value=region_code label=region_name order=region_order defaultValue="WORLD_EX_CA" title="Compare Canada with"/>

<ButtonGroup name=g_standout display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

**<Value data={standout} column=tool/>** differs most: <Value data={standout} column=ca_share fmt=pct1/> of Canadian
<Value data={standout} column=category/> downloads against <Value data={standout} column=vs_share fmt=pct1/> in
{inputs.vs_standout.label}.

<DataTable data={standout} link=link rows=15>
    <Column id=tool/>
    <Column id=category/>
    <Column id=ca_share title="Canada" fmt=pct1/>
    <Column id=vs_share title={inputs.vs_standout.label} fmt=pct1/>
    <Column id=diff_pts title="Gap (points)" fmt='+0.0;-0.0' contentType=delta/>
    <Column id=ca_weekly title="Canadian weekly downloads" fmt=num0/>
</DataTable>

## Canada's market share

```sql leaders
-- The leading tool of each category in Canada in the latest complete period.
with s as (
    select * from tracker.country_share
    where region_code = 'CA' and grain = coalesce(nullif('${inputs.g_leaders}', 'page'), '${inputs.grain}')
)
select category, arg_max(tool, share_pct) as leader, max(share_pct) / 100.0 as share
from s
where period = (select max(period) from s where is_complete)
group by category
order by category
```

<ButtonGroup name=g_leaders display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

<DataTable data={leaders} rows=all>
    <Column id=category/>
    <Column id=leader title="Leader in Canada"/>
    <Column id=share title="Share" fmt=pct1/>
</DataTable>

```sql categories
-- Categories with a market share.
select distinct category from tracker.country_share order by category
```

<Dropdown data={categories} name=category value=category defaultValue="testing" title="Category (applies to the charts below)"/>

```sql ca_single
-- Canada's shares in the category in the latest complete period; tools under 1% are grouped as Other.
with s as (
    select * from tracker.country_share
    where region_code = 'CA' and category = '${inputs.category.value}'
      and grain = coalesce(nullif('${inputs.g_ca}', 'page'), '${inputs.grain}')
)
select case when share_pct < 1 then 'Other (under 1%)' else tool end as name,
       sum(share_pct) / 100.0 as share, sum(share_pct) as value, any_value(period) as period
from s
where period = (select max(period) from s where is_complete)
group by 1
order by name like 'Other%', share desc
```

<ButtonGroup name=ca_chart>
    <ButtonGroupItem valueLabel="Bar" value="bar" default/>
    <ButtonGroupItem valueLabel="Pie" value="pie"/>
</ButtonGroup>

<ButtonGroup name=g_ca display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

{#if inputs.ca_chart === 'pie'}
<ECharts height="420px" config={{
    tooltip: { formatter: (p) => p.name + ': ' + p.value.toFixed(1) + '%' },
    series: [{ type: 'pie', radius: ['35%', '70%'], data: [...ca_single].map((r) => ({ name: r.name, value: r.value })) }]
}}/>
{:else}
<BarChart data={ca_single} x=name y=share swapXY=true yFmt=pct1 sort=false chartAreaHeight=380 title="Share of {inputs.category.value} downloads in Canada, {ca_single[0]?.period ?? ''}"/>
{/if}

## Canada vs other regions

```sql compare
-- Shares in Canada and the comparison region for the category in the latest complete period; tools under 1% in
-- both are grouped as Other.
with s as (
    select * from tracker.country_share
    where region_code in ('CA', '${inputs.vs.value}') and category = '${inputs.category.value}'
      and grain = coalesce(nullif('${inputs.g_compare}', 'page'), '${inputs.grain}')
),
latest as (
    select * from s where period = (select max(period) from s where is_complete and region_code = 'CA')
),
small as (
    select tool from latest group by tool having max(share_pct) < 1
)
select case when tool in (select tool from small) then 'Other (under 1%)' else tool end as name,
       case region_code when 'CA' then 'Canada' else '${inputs.vs.label}' end as region,
       sum(share_pct) / 100.0 as share
from latest
group by 1, 2
order by name like 'Other%', max(share) over (partition by name) desc
```

```sql gap_over_time
-- The gap between Canada and the comparison region over time, for the category's 5 largest tools in Canada.
with s as (
    select * from tracker.country_share
    where region_code in ('CA', '${inputs.vs.value}') and category = '${inputs.category.value}'
      and grain = coalesce(nullif('${inputs.g_compare}', 'page'), '${inputs.grain}')
),
top5 as (
    select tool from s where region_code = 'CA' group by tool order by sum(weekly_downloads) desc limit 5
)
select period_start, tool,
       max(share_pct) filter (where region_code = 'CA') - max(share_pct) filter (where region_code != 'CA') as gap_pts
from s
where tool in (select tool from top5)
group by all
having count(*) = 2
order by period_start
```

<Dropdown data={comparison_regions} name=vs value=region_code label=region_name order=region_order defaultValue="WORLD_EX_CA" title="Compare Canada with"/>

<ButtonGroup name=g_compare display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

<BarChart data={compare} x=name y=share series=region type=grouped swapXY=true yFmt=pct0 sort=false chartAreaHeight=420 title="Share of {inputs.category.value} downloads, Canada vs {inputs.vs.label}"/>

<LineChart data={gap_over_time} x=period_start y=gap_pts series=tool yFmt='+0.0;-0.0' chartAreaHeight=300 title="Canada's share minus {inputs.vs.label}'s, in points (5 largest tools in Canada)"/>

<Details title="Notes and caveats">

- **Country comes from the download's IP address**, so CI runners and cloud servers in Canadian data centres count
  as Canada, and Canadian developers' installs on US cloud runners count as US.
- **Canada is small**: about 1% of downloads. A few busy build systems can move Canadian shares a lot, which is why
  the week view uses the median of the last 8 weeks.
- **World excluding Canada** is the default comparison, so Canada isn't partly compared with itself.
- **At month and quarter grain** shares are ratios of median weekly downloads over the latest complete period.
- **"Other"** groups tools under 1% (in both regions for the comparison chart). Tables list every tool.
- **Before 24 Aug 2026** country downloads are adjusted with the package's overall factor, which is less exact
  than the per-installer adjustment of the world totals.

</Details>
