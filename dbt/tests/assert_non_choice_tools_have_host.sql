-- Fails for any tool whose role, host and subcategory don't match: dependencies and add-ons need a host tool (it may be
-- in another category: Narwhals is mostly installed by Plotly) and no subcategory, choice tools need a subcategory
-- and no host, only choice tools can be `mixed`, and every tool needs at least one PyPI package.
select t.tool, t.role, t.attached_to, t.subcategory, t.mixed, count(p.pypi_name) as packages
from {{ ref('tools') }} as t
left join {{ ref('tool_packages') }} as p on p.tool = t.tool
group by all
having (t.role = 'choice' and (t.attached_to is not null or t.subcategory is null))
    or (t.role <> 'choice' and (t.attached_to is null or t.subcategory is not null or t.mixed))
    or count(p.pypi_name) = 0
