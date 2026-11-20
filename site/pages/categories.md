---
title: Categories
---

```sql categories
select distinct category from tracker.category_share order by category
```

<Dropdown data={categories} name=category value=category defaultValue="dataframes" title="Category"/>

```sql share
select week_start, tool, downloads
from tracker.category_share
where category = '${inputs.category.value}'
order by week_start
```

```sql ranks
select
    s.tool,
    '/tools/' || regexp_replace(lower(s.tool), '[^a-z0-9]+', '-', 'g') as link,
    s.share_pct / 100.0 as share,
    s.downloads,
    m.momentum_pct / 100.0 as momentum,
    m.category_rank as momentum_rank
from tracker.category_share as s
left join tracker.momentum as m using (tool_week_key)
where s.category = '${inputs.category.value}'
  and s.week = (select max(week) from tracker.category_share)
order by share desc
```

```sql change
with first_last as (
    select tool,
           arg_min(share_pct, week_start) as share_first,
           arg_max(share_pct, week_start) as share_last
    from tracker.category_share
    where category = '${inputs.category.value}'
    group by tool
)
select tool, (share_last - share_first) as gain_pts
from first_last
order by gain_pts desc
limit 1
```

## Share over time

**<Value data={ranks} column=tool/>** leads {inputs.category.value} this week with
<Value data={ranks} column=share fmt=pct1/> of the category's downloads, and <Value data={change} column=tool/>
gained the most share over the whole period (<Value data={change} column=gain_pts fmt='+0.0;-0.0'/> points).

<AreaChart data={share} x=week_start y=downloads series=tool type=stacked100 yFmt=pct0 title="Share of category downloads (tracked tools only)"/>

## Ranking this week

Ranked by share; momentum compares the latest 4 weeks with the same stretch 12 weeks earlier.

<DataTable data={ranks} link=link rows=15>
    <Column id=tool/>
    <Column id=share title="Share" fmt=pct1/>
    <Column id=downloads title="Weekly downloads" fmt=num0/>
    <Column id=momentum title="Momentum" fmt=pct1 contentType=delta/>
    <Column id=momentum_rank title="Momentum rank"/>
</DataTable>

Shares are of the 15 tracked tools in each category, not of the whole ecosystem. Tools mostly installed as
dependencies (urllib3, pydantic, attrs, tqdm) have large shares that reflect being pulled in, not being chosen.
