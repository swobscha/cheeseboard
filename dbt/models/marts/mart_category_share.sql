-- Each choice tool's share of its category's downloads, per week, month and quarter. Only `choice` tools above the
-- floor get a share (dependencies, add-ons and below-floor tools are left out).
-- Month and quarter use the ratio of medians: a tool's median weekly downloads over the period's weeks, divided by
-- the sum of those medians over the category's choice tools, so one spike week moves it little and shares still
-- add up to 100%. A week belongs to the month and quarter containing its Thursday (int_week_periods).
{{ config(unique_key='share_key') }}

with weekly as (
    select d.tool, d.category, d.week, d.downloads
    from {{ ref('int_downloads_weekly') }} as d
    join {{ ref('tools') }} as t using (tool)
    where t.role = 'choice' and not t.below_floor
    {% if is_incremental() %}
        and d.{{ weeks_to_rebuild() }}
    {% endif %}
),

by_period as (
    select w.tool, w.category, p.grain, p.period, p.period_start, p.is_complete,
           median(w.downloads) as weekly_downloads
    from weekly as w
    join {{ ref('int_week_periods') }} as p using (week)
    group by all
)

select
    grain || '|' || period || '|' || tool as share_key,
    tool,
    category,
    grain,
    period,
    period_start,
    is_complete,
    round(weekly_downloads, 1) as weekly_downloads,
    round(sum(weekly_downloads) over (partition by category, grain, period), 1) as category_weekly_downloads,
    round(100.0 * weekly_downloads / sum(weekly_downloads) over (partition by category, grain, period), 4) as share_pct
from by_period
qualify sum(weekly_downloads) over (partition by category, grain, period) > 0
