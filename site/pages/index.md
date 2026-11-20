---
title: This week
---

```sql latest
select max(week) as week, max(week_start) as week_start from tracker.momentum
```

```sql gainers
select tool, category, momentum_pct / 100.0 as momentum, avg_4wk
from tracker.momentum
where week = (select max(week) from tracker.momentum)
order by momentum_pct desc
limit 10
```

```sql losers
select tool, category, momentum_pct / 100.0 as momentum, -momentum_pct / 100.0 as decline, avg_4wk
from tracker.momentum
where week = (select max(week) from tracker.momentum)
order by momentum_pct asc
limit 10
```

```sql share_changes
with s as (
    select tool, category, week, share_pct,
           share_pct - lag(share_pct) over (partition by tool order by week) as change_pts
    from tracker.category_share
)
select tool, category, share_pct / 100.0 as share, change_pts
from s
where week = (select max(week) from s) and change_pts is not null
order by abs(change_pts) desc
limit 10
```

Adoption trends for 150 Python developer tools from PyPI downloads and GitHub activity, for the week of <Value data={latest} column=week_start fmt="mmm d, yyyy"/> (<Value data={latest} column=week/>). Updated every Monday.

## Momentum gainers

**<Value data={gainers} column=tool/>** has the strongest momentum: its last 4 weeks averaged <Value data={gainers} column=momentum fmt=pct1/> more downloads than the same stretch 12 weeks earlier.

<BarChart data={gainers} x=tool y=momentum swapXY=true yFmt=pct0 sort=false title="Top 10 by momentum"/>

## Momentum losers

**<Value data={losers} column=tool/>** lost the most ground: its last 4 weeks averaged <Value data={losers} column=decline fmt=pct1/> fewer downloads than the same stretch 12 weeks earlier.

<BarChart data={losers} x=tool y=momentum swapXY=true yFmt=pct0 sort=false title="Bottom 10 by momentum" fillColor="#dc2626"/>

## Biggest share changes this week

The biggest weekly move in category share was **<Value data={share_changes} column=tool/>**: <Value data={share_changes} column=change_pts fmt='+0.00;-0.00'/> points within <Value data={share_changes} column=category/>.

<DataTable data={share_changes} rows=10>
    <Column id=tool/>
    <Column id=category/>
    <Column id=share title="Share" fmt=pct1/>
    <Column id=change_pts title="Change (points)" fmt='+0.00;-0.00' contentType=delta/>
</DataTable>

## Installers

```sql installers
select week_start, 'uv' as installer, uv_pct / 100.0 as share from tracker.installer_share where on_current_basis
union all
select week_start, 'pip', pip_pct / 100.0 from tracker.installer_share where on_current_basis
union all
select week_start, 'poetry', poetry_pct / 100.0 from tracker.installer_share where on_current_basis
order by week_start
```

```sql installers_latest
select uv_pct / 100.0 as uv, pip_pct / 100.0 as pip, week
from tracker.installer_share
order by week desc
limit 1
```

uv installs <Value data={installers_latest} column=uv fmt=pct1/> of these tools now, against <Value data={installers_latest} column=pip fmt=pct1/> for pip. The two were level in early September 2026, and a check against PyPI's logs found pip still slightly ahead in mid-May (48.7% vs 46.5%).

<LineChart data={installers} x=week_start y=share series=installer yFmt=pct0 title="Share of downloads by installer (since PyPI's counting change)"/>

Weeks before 24 Aug 2026 are left out: their installer split can't be corrected reliably. See [Methodology](/methodology).

Momentum compares the latest 4-week average with the 4-week average 12 weeks earlier. See [Methodology](/methodology).
