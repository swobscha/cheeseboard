-- Dependency share: of the PyPI packages released in a period that declare a core dependency on at least one choice
-- tool of a subcategory, the % that depend on each tool. Unweighted: every dependent package counts once, whatever
-- its downloads. Each package counts with its latest release in the period. A tool's own packages are not its
-- dependents (langchain-community -> langchain-core). Non-exclusive: a package using both Requests and HTTPX counts
-- for both, so a subcategory's values add up to more than 100%.
-- Month and quarter count distinct packages released over the whole period (not a median of weekly counts), so
-- tools with a few dependents a week still get stable values.
-- *_no_ai columns leave out packages that also depend on an AI/LLM SDK tool: AI wrappers release often and mostly
-- use HTTPX, so this checks how much they drive the HTTP-client numbers. Null where no such packages remain.
{{ config(unique_key='dependency_key') }}

with releases as (
    select week, package, uploaded_at, tracked_deps
    from {{ ref('stg_pypi_releases') }}
    {% if is_incremental() %}
    where {{ weeks_to_rebuild() }}
    {% endif %}
),

latest as (
    select p.grain, p.period, p.period_start, p.is_complete, r.package, r.tracked_deps
    from releases as r
    join {{ ref('int_week_periods') }} as p using (week)
    qualify row_number() over (partition by p.grain, p.period, r.package order by r.uploaded_at desc) = 1
),

declared as (
    select grain, period, period_start, is_complete, package, unnest(tracked_deps) as dep
    from latest
),

builds_on_ai as (
    -- Packages that declare any AI/LLM SDK tool (choice, dependency or add-on) in the period.
    select distinct d.grain, d.period, d.package
    from declared as d
    join {{ ref('tool_packages') }} as tp on tp.pypi_name = d.dep
    join {{ ref('tools') }} as t on t.tool = tp.tool
    where t.category = 'AI/LLM SDKs'
),

dependents as (
    select distinct d.grain, d.period, d.period_start, d.is_complete, t.category, t.subcategory, t.tool, d.package,
           ai.package is not null as is_ai
    from declared as d
    join {{ ref('tool_packages') }} as tp on tp.pypi_name = d.dep
    join {{ ref('tools') }} as t on t.tool = tp.tool
    left join {{ ref('tool_packages') }} as own on own.pypi_name = d.package and own.tool = t.tool
    left join builds_on_ai as ai on ai.grain = d.grain and ai.period = d.period and ai.package = d.package
    where t.role = 'choice' and not t.below_floor and own.tool is null
),

per_tool as (
    select grain, period, period_start, is_complete, category, subcategory, tool, count(*) as dependents,
           count(*) filter (where not is_ai) as dependents_no_ai
    from dependents
    group by all
),

per_subcategory as (
    select grain, period, subcategory, count(distinct package) as subcategory_dependents,
           count(distinct package) filter (where not is_ai) as subcategory_dependents_no_ai
    from dependents
    group by all
)

select
    t.subcategory || '|' || t.grain || '|' || t.period || '|' || t.tool as dependency_key,
    t.category,
    t.subcategory,
    t.tool,
    t.grain,
    t.period,
    t.period_start,
    t.is_complete,
    t.dependents,
    c.subcategory_dependents,
    round(100.0 * t.dependents / c.subcategory_dependents, 2) as dependent_pct,
    t.dependents_no_ai,
    c.subcategory_dependents_no_ai,
    round(100.0 * t.dependents_no_ai / nullif(c.subcategory_dependents_no_ai, 0), 2) as dependent_pct_no_ai
from per_tool as t
join per_subcategory as c using (grain, period, subcategory)
