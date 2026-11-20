-- One row per tool per ISO week.
-- `downloads` and the installer columns are on PyPI's current counting basis: days up to and including the
-- 2026-08-24 counting change are scaled by int_metadata_factors. `downloads_reported` keeps the raw count.
{{ config(unique_key='tool_week_key') }}

{% set change = "date '" ~ var('pypi_count_change_date') ~ "'" %}

with factors as (
    pivot (select pypi_name, installer, factor from {{ ref('int_metadata_factors') }})
    on installer in ('pip', 'uv', 'poetry', 'other', 'total')
    using any_value(factor)
),

daily as (
    select
        d.*,
        -- Only days on the old counting basis are scaled; later days pass through unchanged.
        case when d.date <= {{ change }} then coalesce(f.pip, 1) else 1 end as f_pip,
        case when d.date <= {{ change }} then coalesce(f.uv, 1) else 1 end as f_uv,
        case when d.date <= {{ change }} then coalesce(f.poetry, 1) else 1 end as f_poetry,
        case when d.date <= {{ change }} then coalesce(f.other, 1) else 1 end as f_other,
        case when d.date <= {{ change }} then coalesce(f.total, 1) else 1 end as f_total
    from {{ ref('stg_downloads') }} as d
    left join factors as f using (pypi_name)
    {% if is_incremental() %}
    where d.week > (select max(week) from {{ this }})
    {% endif %}
)

select
    t.tool || '|' || d.week as tool_week_key,
    t.tool,
    t.category,
    d.week,
    cast(date_trunc('week', min(d.date)) as date) as week_start,  -- ISO weeks start on Monday
    count(*) as days_with_data,
    cast(round(sum(d.pip_downloads * d.f_pip + d.uv_downloads * d.f_uv
                   + d.poetry_downloads * d.f_poetry + d.other_downloads * d.f_other)) as bigint) as downloads,
    sum(d.downloads) as downloads_reported,
    sum(d.mirror_downloads_excluded) as mirror_downloads_excluded,
    cast(round(sum(d.pip_downloads * d.f_pip)) as bigint) as pip_downloads,
    cast(round(sum(d.uv_downloads * d.f_uv)) as bigint) as uv_downloads,
    cast(round(sum(d.poetry_downloads * d.f_poetry)) as bigint) as poetry_downloads,
    cast(round(sum(d.other_downloads * d.f_other)) as bigint) as other_downloads,
    cast(round(sum(d.ca_downloads * d.f_total)) as bigint) as ca_downloads
from daily as d
join {{ ref('tools') }} as t on t.pypi_name = d.pypi_name
group by all
