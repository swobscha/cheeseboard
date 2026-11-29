-- For each dependency and add-on, its downloads relative to its host tool (`tools.attached_to`), per week, month
-- and quarter. attach_ratio = the tool's weekly downloads / the host's weekly downloads (ratio of medians for month
-- and quarter). Near 1 means installed alongside nearly every install of the host; above 1 means other packages
-- pull it in too.
{{ config(unique_key='ratio_key') }}

with attached as (
    select tool, role, attached_to, category
    from {{ ref('tools') }}
    where role <> 'choice'
),

weekly as (
    select d.tool, d.week, d.downloads
    from {{ ref('int_downloads_weekly') }} as d
    where d.tool in (select tool from attached union select attached_to from attached)
    {% if is_incremental() %}
        and d.{{ weeks_to_rebuild() }}
    {% endif %}
),

by_period as (
    select w.tool, p.grain, p.period, p.period_start, p.is_complete, median(w.downloads) as weekly_downloads
    from weekly as w
    join {{ ref('int_week_periods') }} as p using (week)
    group by all
)

select
    a.tool || '|' || t.grain || '|' || t.period as ratio_key,
    a.tool,
    a.role,
    a.attached_to,
    a.category,
    t.grain,
    t.period,
    t.period_start,
    t.is_complete,
    round(t.weekly_downloads, 1) as weekly_downloads,
    round(h.weekly_downloads, 1) as host_weekly_downloads,
    round(t.weekly_downloads / h.weekly_downloads, 4) as attach_ratio
from attached as a
join by_period as t on t.tool = a.tool
join by_period as h on h.tool = a.attached_to and h.grain = t.grain and h.period = t.period
where h.weekly_downloads > 0
