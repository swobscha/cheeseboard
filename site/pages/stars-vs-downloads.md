---
title: Stars vs downloads
---

```sql summary
select
    count(*) as tools,
    median(best_lag_weeks) as median_lag,
    count(*) filter (where best_correlation > 0.3) as strong,
    count(*) filter (where best_correlation > 0.3) / count(*) as strong_share,
    median(best_correlation) as median_corr
from tracker.lead_lag
```

```sql lag_counts
select best_lag_weeks, count(*) as tools
from tracker.lead_lag
group by best_lag_weeks
order by best_lag_weeks
```

```sql tools
select
    tool, category,
    '/tools/' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link,
    best_lag_weeks, best_correlation, correlation_lag_0, weeks_used
from tracker.lead_lag
order by best_correlation desc
```

**Do GitHub stars rise before downloads?** For each tool we correlate weekly new stars with the week-over-week
change in downloads, with stars leading by 0 to 12 weeks, and keep the lag that lines up best.

## How many weeks ahead?

Across <Value data={summary} column=tools/> tools the median best lag is
**<Value data={summary} column=median_lag fmt=num0/> weeks**, but only <Value data={summary} column=strong/>
(<Value data={summary} column=strong_share fmt=pct0/>) show a correlation above 0.3.

<BarChart data={lag_counts} x=best_lag_weeks y=tools title="Tools by best lag (weeks stars lead downloads)"/>

## How strong is the link?

The median best correlation is <Value data={summary} column=median_corr fmt=num2/>; most points sit low, so for
most tools stars are a weak early signal at best.

<ScatterPlot data={tools} x=best_lag_weeks y=best_correlation series=category tooltipTitle=tool title="Best lag vs correlation, one point per tool"/>

## All tools

<DataTable data={tools} link=link search=true rows=15>
    <Column id=tool/>
    <Column id=category/>
    <Column id=best_lag_weeks title="Best lag (weeks)"/>
    <Column id=best_correlation title="Correlation at best lag" fmt=num2/>
    <Column id=correlation_lag_0 title="Correlation, same week" fmt=num2/>
    <Column id=weeks_used title="Weeks"/>
</DataTable>

Correlation doesn't prove causation: a launch or a viral post can drive stars and downloads together. Trying 13
lags per tool also makes the best one look a little better than chance. See [Methodology](/methodology).
