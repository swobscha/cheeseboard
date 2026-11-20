---
title: Switching
---

```sql totals
select sum(packages) as switches, count(distinct quarter) as quarters, min(quarter) as first_q, max(quarter) as last_q
from tracker.switching
```

```sql pairs
select category, from_tool, to_tool, from_tool || ' → ' || to_tool as pair, sum(packages) as packages
from tracker.switching
group by all
order by packages desc
```

```sql net
with flows as (
    select to_tool as tool, category, sum(packages) as n from tracker.switching group by all
    union all
    select from_tool as tool, category, -sum(packages) as n from tracker.switching group by all
)
select tool, category, sum(n) as net_packages
from flows
group by all
order by net_packages desc
```

```sql net_bottom
select * from ${net} order by net_packages asc limit 1
```

```sql pairs_top15
select * from ${pairs} limit 15
```

```sql net_extremes
select * from (select * from ${net} order by net_packages desc limit 10)
union all
select * from (select * from ${net} order by net_packages asc limit 10)
order by net_packages desc
```

```sql top_pairs_quarterly
with top as (select from_tool, to_tool from ${pairs} limit 5)
select
    make_date(cast(left(s.quarter, 4) as integer), (cast(right(s.quarter, 1) as integer) - 1) * 3 + 1, 1) as quarter_start,
    s.from_tool || ' → ' || s.to_tool as pair,
    s.packages
from tracker.switching as s
join top using (from_tool, to_tool)
order by quarter_start
```

```sql top_pair_growth
with top as (select from_tool, to_tool, pair from ${pairs} limit 1),
q as (
    select s.quarter, s.packages from tracker.switching as s join top using (from_tool, to_tool)
)
select (select pair from top) as pair,
       (select packages from q order by quarter limit 1) as first_packages,
       (select quarter from q order by quarter limit 1) as first_quarter,
       (select max(packages) from q) as peak_packages,
       (select quarter from q order by packages desc limit 1) as peak_quarter
```

When a package on PyPI publishes a release that drops one tracked tool from its required dependencies and adds
another tool from the same category, we count it as a switch.

## Most common switches

Between <Value data={totals} column=first_q/> and <Value data={totals} column=last_q/>, packages made <Value data={totals} column=switches fmt=num0/> switches. The most common was <Value data={pairs} column=pair/>
(<Value data={pairs} column=packages fmt=num0/> packages).

<BarChart data={pairs_top15} x=pair y=packages swapXY=true sort=false title="Top 15 switches (packages)"/>

## Who gains and who loses

**<Value data={net} column=tool/>** gained the most packages after subtracting those that left it
(<Value data={net} column=net_packages fmt='+#,##0;-#,##0'/>), while <Value data={net_bottom} column=tool/>
lost the most (<Value data={net_bottom} column=net_packages fmt='+#,##0;-#,##0'/>).

<BarChart data={net_extremes} x=tool y=net_packages swapXY=true sort=false title="Net packages gained (in minus out), top and bottom 10"/>

## Over time

The most common switch, <Value data={top_pair_growth} column=pair/>, went from <Value data={top_pair_growth} column=first_packages/> packages in <Value data={top_pair_growth} column=first_quarter/> to a peak of <Value data={top_pair_growth} column=peak_packages/> in <Value data={top_pair_growth} column=peak_quarter/>. The latest quarter is not complete yet.

<LineChart data={top_pairs_quarterly} x=quarter_start y=packages series=pair xFmt="yyyy-qq" title="Top 5 switches by quarter (packages)"/>

## All switches

<DataTable data={pairs} search=true rows=15>
    <Column id=category/>
    <Column id=from_tool title="From"/>
    <Column id=to_tool title="To"/>
    <Column id=packages title="Packages"/>
</DataTable>

**Read with care.** Every package counts once, whether it has 10 downloads or 10 million, so most switches come
from small packages. Some packages switch back later (69 swapped Requests and HTTPX in both directions). Moving a
tool into an optional extra counts as dropping it. Source: package metadata from PyPI in BigQuery.
