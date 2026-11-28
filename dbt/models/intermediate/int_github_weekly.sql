-- New GitHub stars per tool per ISO week.
-- Weeks come from the star extracts, so every tool gets a row for every extracted week (zero where nothing happened).
{{ config(unique_key='tool_week_key') }}

with weeks as (
    select week, cast(date_trunc('week', min(date)) as date) as week_start  -- ISO weeks start on Monday
    from {{ ref('stg_github_stars') }}
    {% if is_incremental() %}
    where week > (select max(week) from {{ this }})
    {% endif %}
    group by week
),

stars as (
    select repo, week, sum(new_stars) as new_stars
    from {{ ref('stg_github_stars') }}
    where week in (select week from weeks)
    group by all
)

select
    t.tool || '|' || w.week as tool_week_key,
    t.tool,
    t.category,
    t.github_repo,
    w.week,
    w.week_start,
    coalesce(s.new_stars, 0) as new_stars
from {{ ref('tools') }} as t
cross join weeks as w
left join stars as s on s.repo = t.github_repo and s.week = w.week
