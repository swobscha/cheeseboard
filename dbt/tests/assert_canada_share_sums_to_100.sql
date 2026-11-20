-- Fails for any category-week whose Canadian shares don't add up to 100% (within 0.1 points).
select category, week, sum(ca_share_pct) as total_share
from {{ ref('mart_canada_share') }}
group by category, week
having abs(sum(ca_share_pct) - 100) > 0.1
