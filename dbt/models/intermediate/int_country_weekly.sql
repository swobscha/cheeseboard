-- One row per tool, ISO week and region: World, World excluding Canada, and each country in the `countries` seed.
-- Unpivots the country columns of int_downloads_weekly, so stg_downloads stays one wide row per package-day.
-- depends_on: {{ ref('countries') }}
{{ config(unique_key='tool_week_region_key') }}

with weekly as (
    select *
    from {{ ref('int_downloads_weekly') }}
    {% if is_incremental() %}
    where week > (select max(week) from {{ this }})
    {% endif %}
),

regions as (
    select tool, category, week, week_start, 'WORLD' as region_code, downloads from weekly
    union all
    -- Country columns use each package's overall adjustment factor, so this can dip slightly below zero.
    select tool, category, week, week_start, 'WORLD_EX_CA', greatest(downloads - ca_downloads, 0) from weekly
    {%- for c in country_codes() %}
    union all
    select tool, category, week, week_start, '{{ c | upper }}', {{ c }}_downloads from weekly
    {%- endfor %}
)

select
    r.tool || '|' || r.week || '|' || r.region_code as tool_week_region_key,
    r.region_code,
    coalesce(c.country_name, case r.region_code when 'WORLD' then 'World' else 'World excluding Canada' end) as region_name,
    r.tool,
    r.category,
    r.week,
    r.week_start,
    r.downloads
from regions as r
left join {{ ref('countries') }} as c on c.country_code = r.region_code
