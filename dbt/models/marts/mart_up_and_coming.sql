-- Up and coming: choice tools (below-floor ones included) and add-ons growing at least twice as fast as the rest of
-- their category, consistently. Per tool per ISO week:
--   median_13wk / median_13wk_year_ago   medians of weeks t-12..t and of the same 13 weeks a year earlier
--   ratio                                median_13wk / median_13wk_year_ago
--   category_ratio                       the same ratio for the rest of the category (sum of the other tools' medians,
--                                        choice and add-on tools); 1 if the rest had nothing a year ago
--   ratio_vs_category                    ratio / category_ratio
--   weeks_beating_year_ago               how many of the 13 weeks beat their own week 52 weeks earlier
--   jump_week                            latest week in t-64..t with a sudden jump (int_download_jumps), else null
--   qualifies                            ratio >= 2 x category_ratio (or nothing a year ago), >= 9 of 13 weeks beat the
--                                        year before, median_13wk >= 5,000, median_13wk_year_ago < 100,000 (already
--                                        established tools are not "up and coming"), and no jump in the window (growth
--                                        from another package starting to install the tool is not adoption)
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
    select t.tool, t.category, t.role, t.below_floor, w.week, w.week_start, coalesce(d.downloads, 0) as downloads,
           coalesce(j.is_jump, false) as is_jump
    from {{ ref('tools') }} as t
    cross join weeks as w
    left join {{ ref('int_downloads_weekly') }} as d on d.tool = t.tool and d.week = w.week
    left join {{ ref('int_download_jumps') }} as j on j.tool = t.tool and j.week = w.week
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
        sum(case when downloads > downloads_year_ago then 1 else 0 end) over last_13 as weeks_beating_year_ago,
        max(case when is_jump then week end) over last_65 as jump_week
    from paired
    window
        last_13 as (partition by tool order by week_start rows between 12 preceding and current row),
        last_65 as (partition by tool order by week_start rows between 64 preceding and current row)
),

rest_of_category as (
    select
        *,
        sum(median_13wk) over same_week - median_13wk as rest_13wk,
        sum(median_13wk_year_ago) over same_week - median_13wk_year_ago as rest_13wk_year_ago
    from windows
    where weeks_with_year_ago = 13
    window same_week as (partition by category, week)
),

ratios as (
    select
        *,
        case when median_13wk_year_ago > 0 then round(median_13wk / median_13wk_year_ago, 2) end as ratio,
        case when rest_13wk_year_ago > 0 then round(rest_13wk / rest_13wk_year_ago, 2) else 1 end as category_ratio
    from rest_of_category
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
    ratio,
    category_ratio,
    round(ratio / category_ratio, 2) as ratio_vs_category,
    weeks_beating_year_ago,
    jump_week,
    (median_13wk_year_ago = 0 or median_13wk >= 2 * category_ratio * median_13wk_year_ago)
        and weeks_beating_year_ago >= 9 and median_13wk >= 5000 and median_13wk_year_ago < 100000
        and jump_week is null as qualifies
from ratios
{% if is_incremental() %}
    where week > (select max(week) from {{ this }})
{% endif %}
