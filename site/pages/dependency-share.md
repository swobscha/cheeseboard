---
title: Dependency share
sidebar_position: 4
---

```sql categories
-- Categories with dependency share.
select distinct category from tracker.dependency_share order by category
```

What package authors build on. Of the PyPI packages released in a period that declare a dependency on at least
one tool of a category, the share that depend on each tool. Each package counts once, whatever its downloads.

<Dropdown data={categories} name=category value=category defaultValue="HTTP clients" title="Category"/>

<ButtonGroup name=grain title="Time grain for this page">
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter" default/>
</ButtonGroup>

## Over time

```sql dependency_over_time
-- % of the category's dependent packages that depend on each tool, per period; tools that never reach 1% are left out.
with s as (
    select * from tracker.dependency_share
    where category = '${inputs.category.value}'
      and grain = coalesce(nullif('${inputs.g_time}', 'page'), '${inputs.grain}')
)
select period_start, tool, dependent_pct / 100.0 as dependent_share, dependents
from s
where tool in (select tool from s group by tool having max(dependent_pct) >= 1)
order by period_start
```

<ButtonGroup name=g_time display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

<LineChart data={dependency_over_time} x=period_start y=dependent_share series=tool yFmt=pct0 chartAreaHeight=380 title="Share of dependent packages, {inputs.category.value}"/>

## Latest period

```sql latest
-- Every tool's dependents in the latest complete period.
with s as (
    select * from tracker.dependency_share
    where category = '${inputs.category.value}'
      and grain = coalesce(nullif('${inputs.g_latest}', 'page'), '${inputs.grain}')
)
select tool, period, dependents, category_dependents, dependent_pct / 100.0 as dependent_share,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from s
where period = (select max(period) from s where is_complete)
order by dependents desc
```

```sql latest_chart
-- The same, without tools under 1%.
select * from ${latest} where dependent_share >= 0.01
```

<ButtonGroup name=g_latest display=tabs>
    <ButtonGroupItem valueLabel="Page grain" value="page" default/>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter"/>
</ButtonGroup>

In <Value data={latest} column=period/>, <Value data={latest} column=category_dependents fmt=num0/> released
packages depended on at least one tool in {inputs.category.value}; <Value data={latest} column=dependent_share fmt=pct0/> of them
on **<Value data={latest} column=tool/>**.

<BarChart data={latest_chart} x=tool y=dependent_share swapXY=true yFmt=pct0 sort=false chartAreaHeight=360 title="Share of dependent packages, {inputs.category.value}"/>

<DataTable data={latest} link=link search=true rows=15>
    <Column id=tool/>
    <Column id=dependents title="Dependent packages" fmt=num0/>
    <Column id=dependent_share title="Share of dependents" fmt=pct1/>
</DataTable>

<Details title="Notes and caveats">

- **Unweighted.** A package with ten downloads counts as much as one with ten million, so this measures what
  authors build on, not install volume. Compare it with the download-based Market share.
- **Not exclusive.** A package depending on both Requests and HTTPX counts for both, so a category's shares add up
  to more than 100%. That's why there are no pie or stacked charts here.
- **Only packages that release in the period are seen**, using their latest release in it. Long-stable packages
  that never release are missed, and fast-moving ecosystems (AI SDKs) release more often.
- **Month and quarter** count distinct packages released over the whole period (not a median of weeks), so tools
  with few dependents stay stable. Weeks are noisy for smaller tools.
- **Core dependencies only** (`requires_dist` without extras). Optional extras such as `pandas[plot]` are left out.
- **A tool's own packages don't count** as its dependents (langchain-community depending on langchain-core).
- Only choice tools are shown; tools under 1% are left out of the charts but listed in the table.

</Details>
