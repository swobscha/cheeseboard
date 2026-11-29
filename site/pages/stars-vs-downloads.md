---
title: Stars vs downloads
sidebar_position: 6
---

```sql summary
-- How many tools were tested and how many pass each step.
select
    count(*) as tested,
    count(*) filter (where p_value <= 0.05) as p_05,
    count(*) filter (where q_value <= 0.05) as q_05,
    count(*) filter (where passes) as passing,
    round(0.05 * count(*)) as expected_by_chance
from tracker.lead_lag
```

```sql funnel
-- The steps as rows, for the chart.
select 1 as step, 'Tested' as stage, tested as tools from ${summary}
union all select 2, 'Best lag beats 95% of shuffles (p ≤ 0.05)', p_05 from ${summary}
union all select 3, 'Still significant across all tools (q ≤ 0.05)', q_05 from ${summary}
union all select 4, 'Holds up on later data (passes)', passing from ${summary}
order by step
```

```sql tools
-- Every tested tool, strongest evidence first.
select tool, category, best_lag_weeks, best_correlation, correlation_lag_0, p_value, q_value,
       year1_best_lag, year2_correlation, year2_p_value, passes, weeks_used,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from tracker.lead_lag
order by passes desc, q_value, p_value, best_correlation desc
```

**Do GitHub stars rise before downloads?** For each tool we correlate weekly new stars with the week-over-week
change in downloads, with stars leading by 0 to 12 weeks, and keep the lag that lines up best. Then we check
whether that could be chance.

## <Value data={summary} column=passing/> of <Value data={summary} column=tested fmt=num0/> tools pass the permutation test

<Value data={summary} column=p_05/> tools have a best lag that beats 95% of random shuffles of their own data,
about what chance alone gives (<Value data={summary} column=expected_by_chance fmt=num0/> of
<Value data={summary} column=tested fmt=num0/>). After correcting for testing that many tools,
<Value data={summary} column=q_05/> remain, and <Value data={summary} column=passing/> also hold up on the later
weeks they weren't picked on.

<BarChart data={funnel} x=stage y=tools swapXY=true sort=false chartAreaHeight=220 labels=true title="Tools left after each check"/>

## How strong is the link?

<ScatterPlot data={tools} x=best_lag_weeks y=best_correlation series=category tooltipTitle=tool chartAreaHeight=360 title="Best lag vs correlation, one point per tool"/>

## All tested tools

<DataTable data={tools} link=link search=true rows=15>
    <Column id=tool/>
    <Column id=category/>
    <Column id=best_lag_weeks title="Best lag (weeks)"/>
    <Column id=best_correlation title="Correlation at best lag" fmt=num2/>
    <Column id=p_value title="p" fmt=num4/>
    <Column id=q_value title="q" fmt=num3/>
    <Column id=year2_correlation title="Later-weeks correlation" fmt=num2/>
    <Column id=passes title="Passes"/>
</DataTable>

<Details title="Notes and caveats">

- **The test.** Each tool's download changes are shuffled across weeks 10,000 times. Each shuffle keeps its best
  correlation over all 13 lags, so trying 13 lags is accounted for. The p-value is the share of shuffles that line
  up at least as well as the real data.
- **Many tools, some lucky.** With hundreds of tools, about 5% get p ≤ 0.05 by chance. The q-value
  (Benjamini-Hochberg) corrects for that: among tools with q ≤ 0.05, at most about 5% are expected to be false finds.
- **Out of sample.** The best lag is picked on the first 52 weeks, then checked on the later weeks. A tool passes
  only if that later correlation is positive and significant (p ≤ 0.05).
- **Resolution limit.** 10,000 shuffles can't give a p-value below 1 in 10,001. With about 1,000 tools tested, the
  correction needs about half that for the single strongest tool, so one strong tool on its own can't pass; it
  takes several tools at that level (7 here).
- **A best lag of 0 weeks means "same week"**, not stars leading: a launch explains that as well.
- **Shuffling assumes the weeks are interchangeable** when nothing links stars and downloads. Download changes have
  little week-to-week memory, so that roughly holds; seasonal dips shared by both could still slip through, which
  the out-of-sample check guards against.
- **Correlation isn't causation.** A launch or a viral post can drive stars and downloads at the same time.
- **Eligible tools** are tools above the floor (dependencies and add-ons included) with a GitHub repository, at least 52 weeks of download
  changes and stars varying over time. Tools sharing a monorepo (PyArrow, PySpark) use the whole project's stars.
- **GitHub keeps no record of unstars**, so star history only counts stars that still exist.

</Details>
