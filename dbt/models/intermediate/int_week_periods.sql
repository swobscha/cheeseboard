-- One row per extracted ISO week and grain: the week itself, its month and its quarter.
-- A week belongs to the month and quarter that contain its Thursday (the ISO rule), so every week sits in exactly
-- one month and one quarter. `is_complete` is true when every week of the period has been extracted.
-- Rebuilt each run: it has ~400 rows, and the latest periods' completeness changes as weeks arrive.
{{ config(materialized='table') }}

with extracted as (
    select distinct week, week_start
    from {{ ref('int_downloads_weekly') }}
),

calendar as (
    -- Every Monday from before the first extracted quarter to after the last one.
    select cast(monday as date) as week_start, cast(monday as date) + 3 as thursday
    from (select min(week_start) as lo, max(week_start) as hi from extracted) as b,
        generate_series(date_trunc('week', date_trunc('quarter', b.lo) - interval 7 day),
                        b.hi + interval 100 day, interval 7 day) as g(monday)
),

periods as (
    select week_start, 'month' as grain, strftime(thursday, '%Y-%m') as period,
           cast(date_trunc('month', thursday) as date) as period_start
    from calendar
    union all
    select week_start, 'quarter', cast(year(thursday) as varchar) || '-Q' || cast(quarter(thursday) as varchar),
           cast(date_trunc('quarter', thursday) as date)
    from calendar
),

counted as (
    select p.*, e.week,
           count(*) over (partition by p.grain, p.period) as weeks_in_period,
           count(e.week) over (partition by p.grain, p.period) as weeks_extracted
    from periods as p
    left join extracted as e using (week_start)
)

select week || '|week' as week_grain_key, week, week_start, 'week' as grain, week as period, week_start as period_start,
       true as is_complete
from extracted
union all
select week || '|' || grain, week, week_start, grain, period, period_start, weeks_extracted = weeks_in_period
from counted
where week is not null
