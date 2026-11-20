-- Warns (doesn't fail) when a tool's weekly downloads fall more than 80% from the week before.
-- A drop that large is more likely a data problem (rename, extract gap) than a real change.
{{ config(severity='warn') }}

with weekly as (
    select
        tool, week, downloads,
        lag(downloads) over (partition by tool order by week_start) as prev_downloads
    from {{ ref('int_downloads_weekly') }}
)

select tool, week, prev_downloads, downloads,
       round(100.0 * (downloads - prev_downloads) / prev_downloads, 1) as change_pct
from weekly
where prev_downloads > 0 and downloads < 0.2 * prev_downloads
