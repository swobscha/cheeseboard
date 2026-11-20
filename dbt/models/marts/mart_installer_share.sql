-- Share of all tracked downloads by installer, per ISO week.
-- `on_current_basis` is true for weeks fully after PyPI's 2026-08-24 counting change. Earlier weeks use adjusted
-- counts, whose installer split is not reliable (uv was overstated by ~23% on a 2026-05-13 check), so charts of
-- installer share should use current-basis weeks only.
{{ config(unique_key='week') }}

select
    week,
    min(week_start) as week_start,
    min(week_start) > date '{{ var("pypi_count_change_date") }}' as on_current_basis,
    sum(downloads) as downloads,
    round(100.0 * sum(uv_downloads) / sum(downloads), 2) as uv_pct,
    round(100.0 * sum(pip_downloads) / sum(downloads), 2) as pip_pct,
    round(100.0 * sum(poetry_downloads) / sum(downloads), 2) as poetry_pct,
    round(100.0 * sum(other_downloads) / sum(downloads), 2) as other_pct
from {{ ref('int_downloads_weekly') }}
{% if is_incremental() %}
where week > (select max(week) from {{ this }})
{% endif %}
group by week
