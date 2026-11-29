-- Fails for any negative attach ratio, or a dependency or add-on attached to a tool outside its category.
select r.*
from {{ ref('mart_attach_ratio') }} as r
join {{ ref('tools') }} as h on h.tool = r.attached_to
where r.attach_ratio < 0 or h.category <> r.category
