-- PyPI releases that declare a tracked tool as a core dependency, one row per package release.
{{ config(unique_key='release_key') }}

with raw as (
    select *
    from read_parquet('{{ var("raw_path") }}/pypi_releases/*.parquet', filename = true)
    {% if is_incremental() %}
    where week > (select max(week) from {{ this }})
    {% endif %}
)

select
    package || '|' || version as release_key,
    week,
    package,
    version,
    uploaded_at,
    tracked_deps
from raw
qualify row_number() over (partition by package, version order by filename desc) = 1
