-- Fails for any region, subcategory and period whose shares don't add up to 100% (within 0.1 points): both share_pct
-- (without mixed tools, where the subcategory has any others) and share_pct_all.
select region_code, subcategory, grain, period, sum(share_pct) as total_share, sum(share_pct_all) as total_share_all
from {{ ref('mart_country_share') }}
group by region_code, subcategory, grain, period
having (count(share_pct) > 0 and abs(sum(share_pct) - 100) > 0.1)
    or abs(sum(share_pct_all) - 100) > 0.1
