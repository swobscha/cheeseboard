-- Each choice tool's share of its subcategory among downloads from one region (World, a country in the `countries`
-- seed, or the rest of the world for that country: REST_<code>), per week, month and quarter. Same rules as
-- mart_category_share: choice tools above the floor only, shares within a subcategory, share_pct without `mixed`
-- tools and share_pct_all with them, ratio of medians for month and quarter. Periods where a region has no
-- downloads in the subcategory are left out.
{{ config(unique_key='share_key') }}

with weekly as (
    select c.region_code, c.region_name, c.tool, t.category, t.subcategory, t.mixed, c.week, c.downloads
    from {{ ref('int_country_weekly') }} as c
    join {{ ref('tools') }} as t using (tool)
    where t.role = 'choice' and not t.below_floor
    {% if is_incremental() %}
        and c.{{ weeks_to_rebuild() }}
    {% endif %}
),

by_period as (
    select w.region_code, w.region_name, w.tool, w.category, w.subcategory, w.mixed,
           p.grain, p.period, p.period_start, p.is_complete,
           median(w.downloads) as weekly_downloads
    from weekly as w
    join {{ ref('int_week_periods') }} as p using (week)
    group by all
),

totals as (
    select
        *,
        sum(case when not mixed then weekly_downloads end) over sub as subcategory_total,
        sum(weekly_downloads) over sub as subcategory_total_all
    from by_period
    window sub as (partition by region_code, subcategory, grain, period)
)

select
    region_code || '|' || grain || '|' || period || '|' || tool as share_key,
    region_code,
    region_name,
    tool,
    category,
    subcategory,
    mixed,
    grain,
    period,
    period_start,
    is_complete,
    round(weekly_downloads, 1) as weekly_downloads,
    round(subcategory_total, 1) as region_subcategory_weekly_downloads,
    case when not mixed and subcategory_total > 0
        then round(100.0 * weekly_downloads / subcategory_total, 4) end as share_pct,
    round(100.0 * weekly_downloads / subcategory_total_all, 4) as share_pct_all
from totals
where subcategory_total_all > 0
