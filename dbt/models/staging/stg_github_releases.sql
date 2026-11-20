-- Published GitHub releases (drafts excluded in the extract).
{{ config(unique_key='release_key') }}

with raw as (
    select *
    from read_parquet('{{ var("raw_path") }}/github_releases/*.parquet', filename = true)
    {% if is_incremental() %}
    where week > (select coalesce(max(week), '') from {{ this }})
    {% endif %}
)

select
    repo || '|' || tag_name as release_key,
    week,
    repo,
    tag_name,
    published_at,
    prerelease
from raw
qualify row_number() over (partition by repo, tag_name order by filename desc) = 1
