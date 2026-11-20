-- Fails for any category-week whose tool shares don't add up to 100% (within 0.1 points).
select category, week, sum(share_pct) as total_share
from {{ ref('mart_category_share') }}
group by category, week
having abs(sum(share_pct) - 100) > 0.1
