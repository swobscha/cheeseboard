-- One row per tool per ISO week: downloads, share, momentum and GitHub activity.
-- Momentum is empty for a tool's first 15 weeks (see docs/metrics.md).
{{ config(unique_key='tool_week_key') }}

select
    d.tool_week_key,
    d.tool,
    d.category,
    d.week,
    d.week_start,
    d.downloads,
    s.share_pct,
    m.momentum_pct,
    m.category_rank as momentum_rank,
    coalesce(g.new_stars, 0) as new_stars,
    coalesce(g.contributors, 0) as contributors,
    coalesce(g.commits, 0) as commits,
    coalesce(g.releases, 0) as releases
from {{ ref('int_downloads_weekly') }} as d
join {{ ref('mart_category_share') }} as s using (tool_week_key)
left join {{ ref('mart_momentum') }} as m using (tool_week_key)
left join {{ ref('int_github_weekly') }} as g using (tool_week_key)
{% if is_incremental() %}
where d.week > (select max(week) from {{ this }})
{% endif %}
