-- New GitHub stars per repo per day, from the stargazers/history extracts.
{{ config(unique_key='star_key') }}

with raw as (
    select *
    from read_parquet('{{ var("raw_path") }}/github_stars/*.parquet', filename = true)
    {% if is_incremental() %}
    where week > (select max(week) from {{ this }})
    {% endif %}
)

select
    repo || '|' || cast(date as varchar) as star_key,
    week,
    cast(date as date) as date,
    repo,
    cast(stars as bigint) as new_stars
from raw
qualify row_number() over (partition by repo, date order by filename desc) = 1
