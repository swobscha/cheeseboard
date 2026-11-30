-- Fails for any dependency share outside 0-100%, or a tool with more dependents than its subcategory.
select *
from {{ ref('mart_dependency_share') }}
where dependent_pct < 0 or dependent_pct > 100 or dependents > subcategory_dependents
