-- Fails for any tool whose role and attached_to don't match: dependencies and add-ons need a host tool in the
-- same category, choice tools must not have one, and every tool needs at least one PyPI package.
select t.tool, t.role, t.attached_to, h.category as host_category, count(p.pypi_name) as packages
from {{ ref('tools') }} as t
left join {{ ref('tools') }} as h on h.tool = t.attached_to
left join {{ ref('tool_packages') }} as p on p.tool = t.tool
group by all
having (t.role = 'choice' and t.attached_to is not null)
    or (t.role <> 'choice' and (t.attached_to is null or h.category is distinct from t.category))
    or count(p.pypi_name) = 0
