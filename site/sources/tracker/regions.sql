-- One row per region of mart_country_share with its downloads over the quarters, for the region pickers. Built
-- once here, so pages don't group country_share's 2.8 million rows in the browser to list ~23 regions.
select region_code, region_name, sum(weekly_downloads) as downloads
from read_parquet('../data/marts/mart_country_share.parquet')
where grain = 'quarter'
group by region_code, region_name
