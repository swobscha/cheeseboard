-- Sudden jumps in a tool's weekly downloads. is_jump is true in week t when the median of weeks t-3..t is at least
-- 5 times the median of weeks t-7..t-4, both windows have all 4 weeks, and the earlier median is at least 10,000 a
-- week (smaller tools jump on launches and noise). A jump like this usually means another package or a CI setup
-- started installing the tool (huey, pytest-json-ctrf), not that people chose it; marts flag such tools so growth
-- rankings don't mistake it for adoption.
{{ config(unique_key='tool_week_key') }}

with weekly as (
    select tool_week_key, tool, week, week_start, downloads
    from {{ ref('int_downloads_weekly') }}
    {% if is_incremental() %}
    -- Read 7 weeks of history before the new weeks, so their windows are complete.
    where week_start >= (select max(week_start) from {{ this }}) - interval 7 week
    {% endif %}
),

windows as (
    select
        *,
        median(downloads) over recent as median_4wk,
        count(*) over recent as weeks_recent,
        median(downloads) over before as median_4wk_before,
        count(*) over before as weeks_before
    from weekly
    window
        recent as (partition by tool order by week_start range between interval 3 week preceding and current row),
        before as (partition by tool order by week_start range between interval 7 week preceding and interval 4 week preceding)
)

select
    tool_week_key,
    tool,
    week,
    week_start,
    round(median_4wk, 1) as median_4wk,
    round(median_4wk_before, 1) as median_4wk_before,
    coalesce(weeks_recent = 4 and weeks_before = 4 and median_4wk_before >= 10000
             and median_4wk >= 5 * median_4wk_before, false) as is_jump
from windows
{% if is_incremental() %}
where week > (select max(week) from {{ this }})
{% endif %}
