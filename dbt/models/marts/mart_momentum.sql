-- Momentum: the latest 4-week average vs the 4-week average 12 weeks earlier, as a % change, ranked within category.
-- A row is only produced when both 4-week windows are complete and the earlier average is above zero.
{{ config(unique_key='tool_week_key') }}

with weekly as (
    select tool, category, week, week_start, downloads
    from {{ ref('int_downloads_weekly') }}
    {% if is_incremental() %}
    -- Read 15 weeks of history before the new weeks, so their windows are complete.
    where week_start >= (select max(week_start) from {{ this }}) - interval 15 week
    {% endif %}
),

windows as (
    select
        tool, category, week, week_start,
        avg(downloads) over recent as avg_4wk,
        count(*) over recent as weeks_recent,
        avg(downloads) over earlier as avg_4wk_12_weeks_earlier,
        count(*) over earlier as weeks_earlier
    from weekly
    window
        recent as (partition by tool order by week_start range between interval 3 week preceding and current row),
        earlier as (partition by tool order by week_start range between interval 15 week preceding and interval 12 week preceding)
)

select
    tool || '|' || week as tool_week_key,
    tool,
    category,
    week,
    week_start,
    round(avg_4wk, 1) as avg_4wk,
    round(avg_4wk_12_weeks_earlier, 1) as avg_4wk_12_weeks_earlier,
    round(100.0 * (avg_4wk / avg_4wk_12_weeks_earlier - 1), 2) as momentum_pct,
    rank() over (partition by category, week order by avg_4wk / avg_4wk_12_weeks_earlier desc) as category_rank
from windows
where weeks_recent = 4 and weeks_earlier = 4 and avg_4wk_12_weeks_earlier > 0
{% if is_incremental() %}
    and week > (select max(week) from {{ this }})
{% endif %}
