-- Is the challenger signal just tool size or past growth? Run from the repo root:
--   duckdb < powerbi/checks.sql
-- Same rules as the Power BI model: complete quarters only, flag in quarter Q, compare share in Q+2.

create or replace temp table quarters as
with downloads as (
    select tool, subcategory, date_trunc('quarter', period_start)::date as quarter, sum(weekly_downloads) as downloads
    from 'data/marts/mart_category_share.parquet'
    where grain = 'week' and share_pct_all is not null
    group by all
),
shares as (
    select *,
        downloads / sum(downloads) over (partition by subcategory, quarter) as share,
        rank() over (partition by subcategory, quarter order by downloads desc) as share_rank
    from downloads
),
dependents as (  -- last month of each quarter
    select tool, date_trunc('quarter', period_start)::date as quarter,
        dependents * 1.0 / subcategory_dependents as dependency_share
    from 'data/marts/mart_dependency_share.parquet'
    where grain = 'month'
    qualify period_start = max(period_start) over (partition by date_trunc('quarter', period_start))
)
select shares.*, coalesce(dependency_share, 0) - share as gap
from shares left join dependents using (tool, quarter);

create or replace temp table cases as
select now.*, now.gap >= 0.05 as challenger,
    later.share - now.share as share_change,
    now.share - before.share as past_change
from quarters as now
join quarters as later on later.tool = now.tool and later.quarter = now.quarter + interval 6 month
left join quarters as before on before.tool = now.tool and before.quarter = now.quarter - interval 6 month
where now.share_rank > 1 and now.quarter between '2025-01-01' and '2026-01-01';

-- 1. Main result
select challenger, count(*) as cases, count(distinct tool) as tools,
    round(100 * avg((share_change > 0)::int), 1) as gained_share_pct,
    round(100 * median(share_change), 1) as median_change_pts, round(100 * avg(share_change), 1) as mean_change_pts
from cases group by 1 order by 1 desc;

-- 2. By starting size
select case when share < 0.01 then '1: under 1%' when share < 0.05 then '2: 1-5%'
        when share < 0.15 then '3: 5-15%' else '4: 15% and up' end as starting_share,
    challenger, count(*) as cases, round(100 * avg((share_change > 0)::int), 1) as gained_share_pct
from cases group by all order by 1, 2 desc;

-- 3. By whether the tool was already growing over the previous two quarters
select past_change > 0 as already_growing, challenger, count(*) as cases,
    round(100 * avg((share_change > 0)::int), 1) as gained_share_pct
from cases where past_change is not null group by all order by 1 desc, 2 desc;
