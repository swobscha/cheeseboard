```sql tool_weeks
select *, share_pct / 100.0 as share
from tracker.tool_profile
where regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') = '${params.tool}'
order by week_start
```

```sql tool_summary
with p as (
    select * from tracker.tool_profile
    where regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') = '${params.tool}'
),
latest as (select max(week_start) as w from p)
select
    any_value(tool) as tool,
    any_value(category) as category,
    avg(downloads) filter (where week_start > (select w from latest) - interval 28 day) as avg_downloads_4wk,
    arg_max(share_pct, week_start) / 100.0 as share_latest,
    arg_min(share_pct, week_start) / 100.0 as share_first,
    sum(new_stars) filter (where week_start > (select w from latest) - interval 84 day) as stars_12wk,
    avg(contributors) filter (where week_start > (select w from latest) - interval 84 day) as contributors_12wk,
    sum(releases) filter (where week_start > (select w from latest) - interval 364 day) as releases_52wk,
    max(new_stars) as max_week_stars,
    arg_max(week_start, new_stars) as max_stars_week
from p
```

```sql lead_lag
select * from tracker.lead_lag
where regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') = '${params.tool}'
```

# <Value data={tool_summary} column=tool/>

Category: <Value data={tool_summary} column=category/> · <a href="/tools">all tools</a> · <a href="/categories">category view</a>

## Downloads

Over the last 4 weeks, <Value data={tool_summary} column=tool/> averaged <Value data={tool_summary} column=avg_downloads_4wk fmt=num0/> downloads a week (mirror installers excluded).

<LineChart data={tool_weeks} x=week_start y=downloads yFmt=num0 title="Weekly downloads"/>

## Share of category

Its share of <Value data={tool_summary} column=category/> moved from <Value data={tool_summary} column=share_first fmt=pct1/>
to <Value data={tool_summary} column=share_latest fmt=pct1/> over the period shown.

<LineChart data={tool_weeks} x=week_start y=share yFmt=pct1 title="Share of category downloads"/>

## Stars

It gained <Value data={tool_summary} column=stars_12wk fmt=num0/> stars in the last 12 weeks; the busiest week was <Value data={tool_summary} column=max_stars_week fmt="mmm d, yyyy"/> with <Value data={tool_summary} column=max_week_stars fmt=num0/>.

<BarChart data={tool_weeks} x=week_start y=new_stars title="New stars per week"/>

{#if lead_lag.length > 0}

Stars lined up best with download changes at a lag of **<Value data={lead_lag} column=best_lag_weeks/> weeks**
(correlation <Value data={lead_lag} column=best_correlation fmt=num2/>). See <a href="/stars-vs-downloads">Stars vs downloads</a>.

{/if}

## Contributors

On average <Value data={tool_summary} column=contributors_12wk fmt=num1/> people committed to the default branch each week
over the last 12 weeks (bots excluded).

<LineChart data={tool_weeks} x=week_start y=contributors title="Distinct commit authors per week"/>

## Releases

It published <Value data={tool_summary} column=releases_52wk fmt=num0/> GitHub releases in the last 52 weeks. Projects
that tag versions without GitHub releases show zero.

<BarChart data={tool_weeks} x=week_start y=releases title="GitHub releases per week"/>
