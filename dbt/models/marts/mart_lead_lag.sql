-- Do GitHub stars rise before downloads? For each tool, the Pearson correlation between weekly new stars and the
-- week-over-week % change in downloads, with stars leading by 0 to 12 weeks. Keeps the best lag.
-- Rebuilt in full each run: it is one row per tool and every correlation uses the whole history.
{{ config(materialized='table') }}

with weekly as (
    select
        tool, category, week_start, new_stars,
        100.0 * (downloads / nullif(lag(downloads) over (partition by tool order by week_start), 0) - 1) as download_change_pct
    from {{ ref('mart_tool_profile') }}
),

lags as (
    select unnest(range(0, 13)) as lag_weeks
),

by_lag as (
    select
        d.tool, d.category, l.lag_weeks,
        corr(s.new_stars, d.download_change_pct) as correlation,
        count(*) as weeks_used
    from weekly as d
    cross join lags as l
    join weekly as s
        on s.tool = d.tool and s.week_start = d.week_start - to_weeks(cast(l.lag_weeks as integer))
    where d.download_change_pct is not null
    group by all
),

eligible as (
    -- At least 52 paired weeks, and both series must vary (a constant series has no correlation).
    select * from by_lag
    where weeks_used >= 52 and correlation is not null and not isnan(correlation)
)

select
    tool,
    category,
    min(weeks_used) as weeks_used,
    arg_max(lag_weeks, correlation) as best_lag_weeks,
    round(max(correlation), 3) as best_correlation,
    round(max(correlation) filter (where lag_weeks = 0), 3) as correlation_lag_0
from eligible
group by tool, category
having count(*) = 13
