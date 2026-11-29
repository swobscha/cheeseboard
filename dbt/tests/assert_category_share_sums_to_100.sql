-- Fails for any category and period whose tool shares don't add up to 100% (within 0.1 points), at every grain.
select category, grain, period, sum(share_pct) as total_share
from {{ ref('mart_category_share') }}
group by category, grain, period
having abs(sum(share_pct) - 100) > 0.1
