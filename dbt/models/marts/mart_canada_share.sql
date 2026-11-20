-- Category share in Canada vs the world, per tool per ISO week (downloads from Canadian IP addresses).
-- Only category-weeks with Canadian downloads are included.
{{ config(unique_key='tool_week_key') }}

with weekly as (
    select
        tool_week_key, tool, category, week, week_start, downloads, ca_downloads,
        sum(ca_downloads) over (partition by category, week) as category_ca_downloads,
        sum(downloads) over (partition by category, week) as category_downloads
    from {{ ref('int_downloads_weekly') }}
    {% if is_incremental() %}
    where week > (select max(week) from {{ this }})
    {% endif %}
)

select
    tool_week_key, tool, category, week, week_start, downloads, ca_downloads,
    round(100.0 * ca_downloads / category_ca_downloads, 4) as ca_share_pct,
    round(100.0 * downloads / category_downloads, 4) as world_share_pct,
    round(100.0 * ca_downloads / category_ca_downloads - 100.0 * downloads / category_downloads, 4) as ca_minus_world_pts
from weekly
where category_ca_downloads > 0
