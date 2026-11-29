-- Daily downloads per package from the ClickPy extracts, with mirror installers removed.
-- One `xx_downloads` column per country in the `countries` seed.
-- depends_on: {{ ref('countries') }}
{{ config(unique_key='download_key') }}

with raw as (
    select *
    from read_parquet('{{ var("raw_path") }}/clickpy/*.parquet', filename = true)
    {% if is_incremental() %}
    where week > (select max(week) from {{ this }})
    {% endif %}
),

deduped as (
    -- A day can only appear once per package; if files overlap, keep the newest file's row.
    select *
    from raw
    qualify row_number() over (partition by project, date order by filename desc) = 1
)

select
    project || '|' || cast(date as varchar) as download_key,
    week,
    cast(date as date) as date,
    project as pypi_name,
    cast(downloads - mirror as bigint) as downloads,
    cast(mirror as bigint) as mirror_downloads_excluded,
    cast(pip as bigint) as pip_downloads,
    cast(uv as bigint) as uv_downloads,
    cast(poetry as bigint) as poetry_downloads,
    cast(other as bigint) as other_downloads
    {%- for c in country_codes() %},
    cast({{ c }}_downloads - {{ c }}_mirror as bigint) as {{ c }}_downloads
    {%- endfor %}
from deduped
