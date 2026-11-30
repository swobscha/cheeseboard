-- Fails for any negative attach ratio, or a dependency or add-on attached to a tool that isn't tracked. The host may
-- be in another category (Narwhals is mostly installed by Plotly).
select r.*
from {{ ref('mart_attach_ratio') }} as r
left join {{ ref('tools') }} as h on h.tool = r.attached_to
where r.attach_ratio < 0 or h.tool is null
