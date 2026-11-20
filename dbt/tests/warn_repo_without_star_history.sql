-- Warns when a tracked repo has no star history rows at all (wrong repo name, or the endpoint changed).
{{ config(severity='warn') }}

select t.tool, t.github_repo
from {{ ref('tools') }} as t
left join {{ ref('stg_github_stars') }} as s on s.repo = t.github_repo
group by t.tool, t.github_repo
having count(s.repo) = 0
