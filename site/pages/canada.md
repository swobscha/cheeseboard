---
title: Canada vs world
---

```sql categories
select distinct category from tracker.canada_share order by category
```

<Dropdown data={categories} name=category value=category defaultValue="testing" title="Category"/>

```sql recent
-- Average over the last 8 weeks, to smooth out single busy weeks.
select tool, category,
       avg(ca_share_pct) / 100.0 as ca_share,
       avg(world_share_pct) / 100.0 as world_share,
       avg(ca_minus_world_pts) as diff_pts,
       sum(ca_downloads) / 8 as ca_weekly
from tracker.canada_share
where week_start > (select max(week_start) from tracker.canada_share) - interval 56 day
group by tool, category
```

```sql category_long
select tool, 'Canada' as region, ca_share as share from ${recent} where category = '${inputs.category.value}'
union all
select tool, 'World' as region, world_share as share from ${recent} where category = '${inputs.category.value}'
order by share desc
```

```sql category_top
select * from ${recent} where category = '${inputs.category.value}' order by abs(diff_pts) desc limit 1
```

```sql biggest
select tool, category, ca_share, world_share, diff_pts, ca_weekly
from ${recent}
order by abs(diff_pts) desc
limit 15
```

```sql ca_total
select sum(ca_downloads) / sum(downloads) as ca_pct
from tracker.canada_share
where week_start > (select max(week_start) from tracker.canada_share) - interval 56 day
```

Downloads from Canada are <Value data={ca_total} column=ca_pct fmt=pct2/> of all downloads of the tracked tools.
Here we compare each tool's share of its category in Canada with its share worldwide, averaged over the last 8 weeks.

## Biggest differences

**<Value data={biggest} column=tool/>** differs most: <Value data={biggest} column=ca_share fmt=pct1/> of Canadian <Value data={biggest} column=category/> downloads against <Value data={biggest} column=world_share fmt=pct1/> worldwide.

<DataTable data={biggest} rows=15>
    <Column id=tool/>
    <Column id=category/>
    <Column id=ca_share title="Canada" fmt=pct1/>
    <Column id=world_share title="World" fmt=pct1/>
    <Column id=diff_pts title="Gap (pts)" fmt='+0.0;-0.0' contentType=delta/>
</DataTable>

## By category

In {inputs.category.value}, the biggest gap is <Value data={category_top} column=tool/>
(<Value data={category_top} column=diff_pts fmt='+0.0;-0.0'/> points in Canada).

<BarChart data={category_long} x=tool y=share series=region type=grouped yFmt=pct0 swapXY=true title="Share of category downloads, Canada vs world"/>

**Read with care.** Country comes from the IP address of the download, so CI runners and cloud servers in Canadian
data centres count as Canada. With under 1% of downloads, a few busy build systems can move Canadian shares a lot.
