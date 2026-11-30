-- One row per tool: what the dashboard needs to describe and link it (category, subcategory, role, host, GitHub
-- repo, PyPI packages). A copy of the seeds, so it is rebuilt whole on every run; it has no history.
-- main_package is the package named like the tool (e.g. `polars` for Polars), else the first alphabetically.
{{ config(materialized='table') }}

with packages as (
    select
        p.tool,
        string_agg(p.pypi_name, ', ' order by p.pypi_name) as packages,
        coalesce(
            min(p.pypi_name) filter (where p.pypi_name = regexp_replace(lower(t.tool), '[^a-z0-9]+', '-', 'g')),
            min(p.pypi_name)
        ) as main_package
    from {{ ref('tool_packages') }} as p
    join {{ ref('tools') }} as t using (tool)
    group by p.tool
)

select
    t.tool,
    regexp_replace(lower(t.tool), '[^a-z0-9]+', '-', 'g') as slug,
    t.category,
    t.subcategory,
    t.role,
    t.attached_to,
    t.below_floor,
    t.mixed,
    t.github_repo,
    p.packages,
    p.main_package
from {{ ref('tools') }} as t
join packages as p using (tool)
