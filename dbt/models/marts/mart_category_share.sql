-- Each tool's share of its category's downloads, per ISO week.
{{ config(unique_key='tool_week_key') }}

select
    tool_week_key,
    tool,
    category,
    week,
    week_start,
    downloads,
    sum(downloads) over (partition by category, week) as category_downloads,
    round(100.0 * downloads / sum(downloads) over (partition by category, week), 4) as share_pct
from {{ ref('int_downloads_weekly') }}
{% if is_incremental() %}
where week > (select max(week) from {{ this }})
{% endif %}
