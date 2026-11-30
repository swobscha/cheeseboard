-- Each choice tool's share of its subcategory's downloads, per week, month and quarter. Only `choice` tools above
-- the floor get a share (dependencies, add-ons and below-floor tools are left out). Shares are within a subcategory
-- (e.g. testing > test runners), so they only compare tools that do the same job.
--   share_pct      leaves out `mixed` tools (choice tools mostly installed by other packages, such as PyArrow); null
--                  for those tools. The dashboard's default.
--   share_pct_all  includes them.
-- Month and quarter use the ratio of medians: a tool's median weekly downloads over the period's weeks, divided by
-- the sum of those medians over the subcategory's tools, so one spike week moves it little and shares still add up
-- to 100%. A week belongs to the month and quarter containing its Thursday (int_week_periods).
{{ config(unique_key='share_key') }}

with weekly as (
    select d.tool, t.category, t.subcategory, t.mixed, d.week, d.downloads
    from {{ ref('int_downloads_weekly') }} as d
    join {{ ref('tools') }} as t using (tool)
    where t.role = 'choice' and not t.below_floor
    {% if is_incremental() %}
        and d.{{ weeks_to_rebuild() }}
    {% endif %}
),

by_period as (
    select w.tool, w.category, w.subcategory, w.mixed, p.grain, p.period, p.period_start, p.is_complete,
           median(w.downloads) as weekly_downloads
    from weekly as w
    join {{ ref('int_week_periods') }} as p using (week)
    group by all
),

totals as (
    select
        *,
        sum(case when not mixed then weekly_downloads end) over sub as subcategory_total,
        sum(weekly_downloads) over sub as subcategory_total_all
    from by_period
    window sub as (partition by subcategory, grain, period)
)

select
    grain || '|' || period || '|' || tool as share_key,
    tool,
    category,
    subcategory,
    mixed,
    grain,
    period,
    period_start,
    is_complete,
    round(weekly_downloads, 1) as weekly_downloads,
    round(subcategory_total, 1) as subcategory_weekly_downloads,
    round(subcategory_total_all, 1) as subcategory_weekly_downloads_all,
    case when not mixed and subcategory_total > 0
        then round(100.0 * weekly_downloads / subcategory_total, 4) end as share_pct,
    round(100.0 * weekly_downloads / subcategory_total_all, 4) as share_pct_all
from totals
where subcategory_total_all > 0
