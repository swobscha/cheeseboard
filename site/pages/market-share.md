---
title: Market share
sidebar_position: 2
---

```sql categories
-- Categories with a market share.
select distinct category from tracker.category_share order by category
```

```sql regions
-- World first, then Canada, then the top-10 countries by downloads.
select region_code, region_name,
       case region_code when 'WORLD' then 0 when 'CA' then 1 else 2 end as region_order,
       sum(weekly_downloads) as downloads
from tracker.country_share
where grain = 'quarter' and region_code != 'WORLD_EX_CA'
group by all
order by region_order, downloads desc
```

How each category's downloads split between the tools people choose between. Dependencies and add-ons are left
out of the shares and get their own tables at the bottom.

<Dropdown data={categories} name=category value=category defaultValue="dataframes" title="Category"/>

<ButtonGroup name=grain title="Time grain for this page">
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month" default/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

<Dropdown data={regions} name=region value=region_code label=region_name order=region_order defaultValue="WORLD" title="Region (applies to the share charts and ranking)"/>

## Share over time

```sql share_over_time
-- The category's shares per period in the chosen region; tools under 1% over the whole window are grouped as Other.
with s as (
    select tool, period_start, weekly_downloads, share_pct
    from tracker.country_share
    where region_code = '${inputs.region.value}' and category = '${inputs.category.value}'
      and grain = coalesce(nullif('${inputs.g_time}', 'page'), '${inputs.grain}')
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

<ButtonGroup name=share_chart>
    <ButtonGroupItem valueLabel="Line" value="line" default/>
    <ButtonGroupItem valueLabel="Stacked area" value="area"/>
</ButtonGroup>

<ButtonGroup name=g_time display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

{#if inputs.share_chart === 'area'}
<AreaChart data={share_over_time} x=period_start y=downloads series=tool type=stacked100 yFmt=pct0 chartAreaHeight=380 title="Share of category downloads, {inputs.region.label}"/>
{:else}
<LineChart data={share_over_time} x=period_start y=share series=tool yFmt=pct0 chartAreaHeight=380 title="Share of category downloads, {inputs.region.label}"/>
{/if}

## Share in one period

```sql single_period
-- The latest complete period at the chosen grain.
select max(period) as period
from tracker.country_share
where region_code = '${inputs.region.value}' and category = '${inputs.category.value}'
  and grain = coalesce(nullif('${inputs.g_single}', 'page'), '${inputs.grain}') and is_complete
```

```sql single_share
-- Shares in that period; tools under 1% are grouped as Other.
select case when share_pct < 1 then 'Other (under 1%)' else tool end as name,
       sum(share_pct) / 100.0 as share, sum(share_pct) as value
from tracker.country_share
where region_code = '${inputs.region.value}' and category = '${inputs.category.value}'
  and grain = coalesce(nullif('${inputs.g_single}', 'page'), '${inputs.grain}')
  and period = (select period from ${single_period})
group by 1
order by name like 'Other%', share desc
```

<ButtonGroup name=single_chart>
    <ButtonGroupItem valueLabel="Bar" value="bar" default/>
    <ButtonGroupItem valueLabel="Pie" value="pie"/>
</ButtonGroup>

<ButtonGroup name=g_single display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

**<Value data={single_share} column=name/>** leads {inputs.category.value} in <Value data={single_period} column=period/>
with <Value data={single_share} column=share fmt=pct1/> of the category's downloads in {inputs.region.label}.

{#if inputs.single_chart === 'pie'}
<ECharts height="420px" config={{
    tooltip: { formatter: (p) => p.name + ': ' + p.value.toFixed(1) + '%' },
    series: [{ type: 'pie', radius: ['35%', '70%'], data: [...single_share].map((r) => ({ name: r.name, value: r.value })) }]
}}/>
{:else}
<BarChart data={single_share} x=name y=share swapXY=true yFmt=pct1 sort=false chartAreaHeight=380 title="Share of category downloads, {inputs.region.label}"/>
{/if}

## Ranking

```sql ranking_period
-- The latest complete period at the chosen grain.
select max(period) as period
from tracker.country_share
where region_code = '${inputs.region.value}'
  and grain = coalesce(nullif('${inputs.g_rank}', 'page'), '${inputs.grain}') and is_complete
```

```sql ranking
-- Every choice tool in the category, with worldwide YoY and QoQ as of the period's last week.
with momentum as (
    select tool, arg_max(yoy_pct, week) as yoy_pct, arg_max(qoq_pct, week) as qoq_pct
    from tracker.momentum
    where case coalesce(nullif('${inputs.g_rank}', 'page'), '${inputs.grain}')
              when 'week' then week
              when 'month' then strftime(week_start + interval 3 day, '%Y-%m')
              else strftime(week_start + interval 3 day, '%Y') || '-Q' || quarter(week_start + interval 3 day) end
          = (select period from ${ranking_period})
    group by tool
)
select s.tool, s.share_pct / 100.0 as share, s.weekly_downloads,
       m.yoy_pct / 100.0 as yoy, m.qoq_pct / 100.0 as qoq, count(*) over () as tools,
       '/tools?tool=' || regexp_replace(lower(s.tool), '[^a-z0-9]+', '-', 'g') as link
from tracker.country_share as s
left join momentum as m using (tool)
where s.region_code = '${inputs.region.value}' and s.category = '${inputs.category.value}'
  and s.grain = coalesce(nullif('${inputs.g_rank}', 'page'), '${inputs.grain}')
  and s.period = (select period from ${ranking_period})
order by share desc
```

<ButtonGroup name=g_rank display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

All <Value data={ranking} column=tools/> choice tools in {inputs.category.value},
<Value data={ranking_period} column=period/>, {inputs.region.label}. YoY and QoQ are worldwide.

<DataTable data={ranking} link=link search=true rows=20>
    <Column id=tool/>
    <Column id=share title="Share" fmt=pct1/>
    <Column id=weekly_downloads title="Weekly downloads" fmt=num0/>
    <Column id=yoy title="YoY" fmt=pct0 contentType=delta/>
    <Column id=qoq title="QoQ" fmt=pct0 contentType=delta/>
</DataTable>

## Dependencies and add-ons

```sql attach
-- Dependencies and add-ons in the category, worldwide, in the latest complete period: downloads relative to the host tool.
select tool, role, attached_to, weekly_downloads, host_weekly_downloads, attach_ratio,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from tracker.attach_ratio
where category = '${inputs.category.value}'
  and grain = coalesce(nullif('${inputs.g_attach}', 'page'), '${inputs.grain}')
  and period = (select max(period) from tracker.attach_ratio
                where grain = coalesce(nullif('${inputs.g_attach}', 'page'), '${inputs.grain}') and is_complete)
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

<ButtonGroup name=g_attach display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

Worldwide. The attach ratio is the tool's downloads divided by its host's: near 1 means nearly every install of
the host brings it; above 1 means other packages pull it in too.

**Dependencies**: mostly installed because another tool needs them.

<DataTable data={dependencies} link=link rows=all>
    <Column id=tool/>
    <Column id=attached_to title="Host tool"/>
    <Column id=weekly_downloads title="Weekly downloads" fmt=num0/>
    <Column id=host_weekly_downloads title="Host weekly downloads" fmt=num0/>
    <Column id=attach_ratio title="Attach ratio" fmt=num2/>
</DataTable>

**Add-ons**: extend one tool.

<DataTable data={addons} link=link rows=all>
    <Column id=tool/>
    <Column id=attached_to title="Host tool"/>
    <Column id=weekly_downloads title="Weekly downloads" fmt=num0/>
    <Column id=host_weekly_downloads title="Host weekly downloads" fmt=num0/>
    <Column id=attach_ratio title="Attach ratio" fmt=num2/>
</DataTable>

<Details title="Notes and caveats">

- **Shares are of the tracked choice tools**, not of the whole ecosystem. Tools with under about 1,000 downloads a
  week are left out.
- **At month and quarter grain** a tool's value is its median weekly downloads over the period, and shares are
  ratios of those medians, so one busy week barely moves them and they still add up to 100%.
- **The single-period chart and the ranking** show the latest complete period; the current month or quarter is
  left out until all its weeks are in.
- **"Other"** groups tools under 1% (over the window shown for the over-time chart, in the period shown for the
  single-period chart). The ranking still lists every tool.
- **Mixed tools** (Pydantic, attrs, PyArrow) are both chosen and pulled in by other packages, so part of their share
  is dependency traffic.
- **Regions** come from the downloading IP address, so CI runners and cloud servers count where they run. Smaller
  countries have far fewer downloads, so a few busy build systems can move their shares a lot.
- **Before 24 Aug 2026** downloads are adjusted estimates (see Methodology on the Overview page).

</Details>
