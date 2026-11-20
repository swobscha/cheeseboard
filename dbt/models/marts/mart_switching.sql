-- Switching: a package release that drops a tracked tool from its core dependencies and adds another tracked tool
-- from the same category, compared with that package's previous release. Counted by quarter of the new release.
-- Rebuilt in full each run (one small row per quarter and tool pair); comparing releases needs each package's history.
{{ config(materialized='table') }}

with releases as (
    select
        package, version, uploaded_at, tracked_deps,
        lag(tracked_deps) over (partition by package order by uploaded_at, version) as previous_deps
    from {{ ref('stg_pypi_releases') }}
),

changes as (
    select
        package, uploaded_at,
        list_filter(previous_deps, lambda x: not list_contains(tracked_deps, x)) as removed,
        list_filter(tracked_deps, lambda x: not list_contains(previous_deps, x)) as added
    from releases
    where previous_deps is not null
      and uploaded_at >= timestamp '{{ var("switching_start") }}'
),

pairs as (
    select c.package, c.uploaded_at, r.from_name, a.to_name
    from changes as c
    cross join unnest(c.removed) as r(from_name)
    cross join unnest(c.added) as a(to_name)
)

select
    cast(year(p.uploaded_at) as varchar) || '-Q' || cast(quarter(p.uploaded_at) as varchar)
        || '|' || f.tool || '|' || t.tool as switch_key,
    cast(year(p.uploaded_at) as varchar) || '-Q' || cast(quarter(p.uploaded_at) as varchar) as quarter,
    f.category,
    f.tool as from_tool,
    t.tool as to_tool,
    count(distinct p.package) as packages,
    count(*) as releases
from pairs as p
join {{ ref('tools') }} as f on f.pypi_name = p.from_name
join {{ ref('tools') }} as t on t.pypi_name = p.to_name and t.category = f.category
group by all
