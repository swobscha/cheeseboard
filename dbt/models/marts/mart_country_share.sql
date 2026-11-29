-- Each choice tool's share of its category among downloads from one region (World, a country in the `countries`
-- seed, or the rest of the world for that country: REST_<code>), per week, month and quarter. Same rules as mart_category_share: choice tools
-- above the floor only, ratio of medians for month and quarter. Periods where a region has no downloads in the
-- category are left out.
{{ config(unique_key='share_key') }}

with weekly as (
    select c.region_code, c.region_name, c.tool, c.category, c.week, c.downloads
    from {{ ref('int_country_weekly') }} as c
    join {{ ref('tools') }} as t using (tool)
    where t.role = 'choice' and not t.below_floor
    {% if is_incremental() %}
        and c.{{ weeks_to_rebuild() }}
    {% endif %}
),

by_period as (
    select w.region_code, w.region_name, w.tool, w.category, p.grain, p.period, p.period_start, p.is_complete,
           median(w.downloads) as weekly_downloads
    from weekly as w
    join {{ ref('int_week_periods') }} as p using (week)
    group by all
)

select
    region_code || '|' || grain || '|' || period || '|' || tool as share_key,
    region_code,
    region_name,
    tool,
    category,
    grain,
    period,
    period_start,
    is_complete,
    round(weekly_downloads, 1) as weekly_downloads,
    round(sum(weekly_downloads) over cat, 1) as region_category_weekly_downloads,
    round(100.0 * weekly_downloads / sum(weekly_downloads) over cat, 4) as share_pct
from by_period
window cat as (partition by region_code, category, grain, period)
qualify sum(weekly_downloads) over cat > 0
