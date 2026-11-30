-- Year-over-year and quarter-over-quarter momentum per tool per ISO week, from 13-week medians (one spike week
-- barely moves a median):
--   median_13wk           weeks t-12..t
--   median_13wk_prior     weeks t-25..t-13  -> qoq_pct = 100 x (median_13wk / median_13wk_prior - 1)
--   median_13wk_year_ago  weeks t-64..t-52  -> yoy_pct = 100 x (median_13wk / median_13wk_year_ago - 1)
-- A % is only produced when both windows have all 13 weeks and the base median is above zero. YoY also compares
-- adjusted pre-change downloads with current ones (int_metadata_factors, typical error 7-13%).
-- yoy_rank and qoq_rank rank the subcategory's choice tools above the floor (1 = fastest growth); null for others.
-- jump_week is the latest week in t-64..t where downloads jumped suddenly (int_download_jumps), so the YoY window
-- spans the jump and the growth is likely another package starting to install the tool; null if none.
{{ config(unique_key='tool_week_key') }}

with weekly as (
    select d.tool, d.category, t.subcategory, d.week, d.week_start, d.downloads,
           t.role = 'choice' and not t.below_floor as is_ranked, j.is_jump
    from {{ ref('int_downloads_weekly') }} as d
    join {{ ref('tools') }} as t using (tool)
    left join {{ ref('int_download_jumps') }} as j using (tool_week_key)
    {% if is_incremental() %}
    -- Read 64 weeks of history before the new weeks, so their windows are complete.
    where d.week_start >= (select max(week_start) from {{ this }}) - interval 64 week
    {% endif %}
),

windows as (
    select
        *,
        max(case when is_jump then week end) over last_65 as jump_week,
        median(downloads) over now_13 as median_13wk,
        count(*) over now_13 as weeks_now,
        median(downloads) over prior_13 as median_13wk_prior,
        count(*) over prior_13 as weeks_prior,
        median(downloads) over year_ago_13 as median_13wk_year_ago,
        count(*) over year_ago_13 as weeks_year_ago
    from weekly
    window
        last_65 as (partition by tool order by week_start range between interval 64 week preceding and current row),
        now_13 as (partition by tool order by week_start range between interval 12 week preceding and current row),
        prior_13 as (partition by tool order by week_start range between interval 25 week preceding and interval 13 week preceding),
        year_ago_13 as (partition by tool order by week_start range between interval 64 week preceding and interval 52 week preceding)
),

changes as (
    select
        tool, category, subcategory, week, week_start, is_ranked, jump_week, median_13wk,
        case when weeks_prior = 13 then median_13wk_prior end as median_13wk_prior,
        case when weeks_year_ago = 13 then median_13wk_year_ago end as median_13wk_year_ago,
        case when weeks_prior = 13 and median_13wk_prior > 0
            then 100.0 * (median_13wk / median_13wk_prior - 1) end as qoq_pct,
        case when weeks_year_ago = 13 and median_13wk_year_ago > 0
            then 100.0 * (median_13wk / median_13wk_year_ago - 1) end as yoy_pct
    from windows
    where weeks_now = 13
    {% if is_incremental() %}
        and week > (select max(week) from {{ this }})
    {% endif %}
)

select
    tool || '|' || week as tool_week_key,
    tool,
    category,
    subcategory,
    week,
    week_start,
    jump_week,
    round(median_13wk, 1) as median_13wk,
    round(median_13wk_prior, 1) as median_13wk_prior,
    round(median_13wk_year_ago, 1) as median_13wk_year_ago,
    round(yoy_pct, 2) as yoy_pct,
    round(qoq_pct, 2) as qoq_pct,
    case when is_ranked and yoy_pct is not null then rank() over (
        partition by subcategory, week, is_ranked and yoy_pct is not null order by yoy_pct desc) end as yoy_rank,
    case when is_ranked and qoq_pct is not null then rank() over (
        partition by subcategory, week, is_ranked and qoq_pct is not null order by qoq_pct desc) end as qoq_rank
from changes
where qoq_pct is not null or yoy_pct is not null
