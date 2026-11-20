-- New stars, contributors, commits and releases per tool per ISO week.
-- Weeks come from the star extracts, so every tool gets a row for every extracted week (zeros where nothing happened).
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
),

commits as (
    select repo, week, count(*) as commits, count(distinct author) as contributors
    from {{ ref('stg_github_commits') }}
    where week in (select week from weeks)
    group by all
),

releases as (
    select repo, week, count(*) as releases, count(*) filter (where not prerelease) as stable_releases
    from {{ ref('stg_github_releases') }}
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
    coalesce(s.new_stars, 0) as new_stars,
    coalesce(c.contributors, 0) as contributors,
    coalesce(c.commits, 0) as commits,
    coalesce(r.releases, 0) as releases,
    coalesce(r.stable_releases, 0) as stable_releases
from {{ ref('tools') }} as t
cross join weeks as w
left join stars as s on s.repo = t.github_repo and s.week = w.week
left join commits as c on c.repo = t.github_repo and c.week = w.week
left join releases as r on r.repo = t.github_repo and r.week = w.week
