-- Share of all tracked downloads by installer, per week, month and quarter (ratio of medians for month and quarter).
-- `on_current_basis` is true for periods fully after PyPI's 2026-08-24 counting change. Earlier periods use adjusted
-- counts, whose installer split is not reliable (uv was overstated by ~23% on a 2026-05-13 check), so charts of
-- installer share should use current-basis periods only.
{{ config(unique_key='installer_key') }}

with weekly as (
    select week, min(week_start) as week_start, sum(downloads) as downloads, sum(uv_downloads) as uv,
           sum(pip_downloads) as pip, sum(poetry_downloads) as poetry, sum(other_downloads) as other
    from {{ ref('int_downloads_weekly') }}
    {% if is_incremental() %}
    where {{ weeks_to_rebuild() }}
    {% endif %}
    group by week
),

by_period as (
    select p.grain, p.period, p.period_start, p.is_complete,
           min(w.week_start) > date '{{ var("pypi_count_change_date") }}' as on_current_basis,
           median(w.downloads) as downloads, median(w.uv) as uv, median(w.pip) as pip,
           median(w.poetry) as poetry, median(w.other) as other
    from weekly as w
    join {{ ref('int_week_periods') }} as p using (week)
    group by all
)

select
    grain || '|' || period as installer_key,
    grain,
    period,
    period_start,
    is_complete,
    on_current_basis,
    round(downloads, 1) as weekly_downloads,
    round(100.0 * uv / (uv + pip + poetry + other), 2) as uv_pct,
    round(100.0 * pip / (uv + pip + poetry + other), 2) as pip_pct,
    round(100.0 * poetry / (uv + pip + poetry + other), 2) as poetry_pct,
    round(100.0 * other / (uv + pip + poetry + other), 2) as other_pct
from by_period
