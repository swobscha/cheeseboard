-- Up and coming: choice tools (below-floor ones included) and add-ons whose downloads at least doubled on a year
-- earlier, consistently. Per tool per ISO week:
--   median_13wk / median_13wk_year_ago   medians of weeks t-12..t and of the same 13 weeks a year earlier
--   weeks_beating_year_ago               how many of the 13 weeks beat their own week 52 weeks earlier
--   qualifies                            ratio >= 2 (or nothing a year ago), >= 9 of 13 weeks beat the year before,
--                                        and median_13wk >= 500
-- Weeks without downloads count as 0, so tools that did not exist a year ago can qualify. Rows start once the
-- year-ago window is inside the extracted history (the 65th week).
{{ config(unique_key='tool_week_key') }}

with weeks as (
    select week, period_start as week_start
    from {{ ref('int_week_periods') }}
    where grain = 'week'
    {% if is_incremental() %}
        and period_start >= (select max(week_start) from {{ this }}) - interval 64 week
    {% endif %}
),

grid as (
    -- Every tracked tool in every week, 0 where it had no downloads (weeks are consecutive).
    select t.tool, t.category, t.role, t.below_floor, w.week, w.week_start, coalesce(d.downloads, 0) as downloads
    from {{ ref('tools') }} as t
    cross join weeks as w
    left join {{ ref('int_downloads_weekly') }} as d on d.tool = t.tool and d.week = w.week
    where t.role in ('choice', 'add-on')
),

paired as (
    select *, lag(downloads, 52) over (partition by tool order by week_start) as downloads_year_ago
    from grid
),

windows as (
    select
        *,
        median(downloads) over last_13 as median_13wk,
        median(downloads_year_ago) over last_13 as median_13wk_year_ago,
        count(downloads_year_ago) over last_13 as weeks_with_year_ago,
        sum(case when downloads > downloads_year_ago then 1 else 0 end) over last_13 as weeks_beating_year_ago
    from paired
    window last_13 as (partition by tool order by week_start rows between 12 preceding and current row)
)

select
    tool || '|' || week as tool_week_key,
    tool,
    category,
    role,
    below_floor,
    week,
    week_start,
    round(median_13wk, 1) as median_13wk,
    round(median_13wk_year_ago, 1) as median_13wk_year_ago,
    case when median_13wk_year_ago > 0 then round(median_13wk / median_13wk_year_ago, 2) end as ratio,
    weeks_beating_year_ago,
    (median_13wk_year_ago = 0 or median_13wk / median_13wk_year_ago >= 2)
        and weeks_beating_year_ago >= 9 and median_13wk >= 500 as qualifies
from windows
where weeks_with_year_ago = 13
{% if is_incremental() %}
    and week > (select max(week) from {{ this }})
{% endif %}
