-- Fails for any region, category and period whose tool shares don't add up to 100% (within 0.1 points).
select region_code, category, grain, period, sum(share_pct) as total_share
from {{ ref('mart_country_share') }}
group by region_code, category, grain, period
having abs(sum(share_pct) - 100) > 0.1
