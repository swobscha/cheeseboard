-- Commits on each repo's default branch, bots excluded (in the extract).
{{ config(unique_key='commit_key') }}

with raw as (
    select *
    from read_parquet('{{ var("raw_path") }}/github_commits/*.parquet', filename = true)
    {% if is_incremental() %}
    where week > (select coalesce(max(week), '') from {{ this }})
    {% endif %}
)

select
    repo || '|' || sha as commit_key,
    week,
    repo,
    sha,
    committed_at,
    author
from raw
qualify row_number() over (partition by repo, sha order by filename desc) = 1
