-- One row per tool per ISO week: downloads, weekly share of its subcategory (choice tools above the floor only;
-- share_pct leaves out tools mostly installed by other packages, share_pct_all includes them), YoY and QoQ momentum,
-- the latest sudden jump in downloads, and new GitHub stars.
{{ config(unique_key='tool_week_key') }}

select
    d.tool_week_key,
    d.tool,
    d.category,
    t.subcategory,
    t.role,
    t.mixed,
    d.week,
    d.week_start,
    d.downloads,
    s.share_pct,
    s.share_pct_all,
    m.yoy_pct,
    m.qoq_pct,
    m.jump_week,
    coalesce(g.new_stars, 0) as new_stars
from {{ ref('int_downloads_weekly') }} as d
join {{ ref('tools') }} as t using (tool)
left join {{ ref('mart_category_share') }} as s on s.grain = 'week' and s.period = d.week and s.tool = d.tool
left join {{ ref('mart_momentum') }} as m using (tool_week_key)
left join {{ ref('int_github_weekly') }} as g using (tool_week_key)
{% if is_incremental() %}
where d.week > (select max(week) from {{ this }})
{% endif %}
