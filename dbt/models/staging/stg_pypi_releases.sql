-- PyPI releases that declare a tracked tool as a core dependency, one row per package release.
-- The weekly release extract only runs when the BigQuery key is available, so the raw folder can be empty;
-- then an incremental run adds nothing instead of failing.
{{ config(unique_key='release_key') }}

{% set raw_glob = var("raw_path") ~ "/pypi_releases/*.parquet" %}
{% set n_files = 0 %}
{% if execute %}
    {% set n_files = run_query("select count(*) from glob('" ~ raw_glob ~ "')").columns[0].values()[0] %}
{% endif %}

{% if n_files == 0 and is_incremental() %}

select * from {{ this }} where false

{% else %}

with raw as (
    select *
    from read_parquet('{{ raw_glob }}', filename = true)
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

{% endif %}
