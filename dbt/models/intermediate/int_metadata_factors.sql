-- Scaling factors for PyPI's counting change on 2026-08-24, when .metadata requests stopped being counted.
-- For each package and installer, factor = median daily downloads in the 28 days after the change divided by the
-- median in the 28 days before (the change day itself is left out). Medians keep a one-week spike from skewing it.
-- Capped at 1, since the change could only remove requests. Pre-change downloads are multiplied by these factors.
-- Rebuilt in full each run: it only reads the fixed 8 weeks around the change.
{{ config(materialized='table') }}

{% set change = "date '" ~ var('pypi_count_change_date') ~ "'" %}
{% set days = var('adjustment_window_days') %}

with buckets as (
    unpivot (
        select pypi_name, date, pip_downloads as pip, uv_downloads as uv, poetry_downloads as poetry,
               other_downloads as other, downloads as total
        from {{ ref('stg_downloads') }}
        where date between {{ change }} - {{ days }} and {{ change }} + {{ days }}
    )
    on pip, uv, poetry, other, total
    into name installer value daily_downloads
),

medians as (
    select
        pypi_name,
        installer,
        median(daily_downloads) filter (where date < {{ change }}) as median_before,
        median(daily_downloads) filter (where date > {{ change }}) as median_after
    from buckets
    group by all
)

select
    pypi_name || '|' || installer as factor_key,
    pypi_name,
    installer,
    median_before,
    median_after,
    least(coalesce(median_after / nullif(median_before, 0), 1), 1) as factor
from medians
