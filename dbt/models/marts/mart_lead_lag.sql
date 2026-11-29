-- Do GitHub stars rise before downloads? Per tool, the Pearson correlation between weekly new stars S(t-k) and the
-- week-over-week % change in downloads D(t), for stars leading by k = 0..12 weeks, and whether the best one is real:
--   1. Permutation test: shuffle D across weeks {{ var('lead_lag_shuffles') }} times; p_value is the share of
--      shuffles whose best correlation (over all 13 lags) is at least the observed best. Taking the best lag in
--      every shuffle too accounts for trying 13 lags.
--   2. Benjamini-Hochberg across all tested tools: q_value controls the false discovery rate.
--   3. Out of sample: pick the best lag on the first 52 weeks only, then check that lag on the later weeks
--      (one-sided p from Fisher's z).
-- passes = q_value <= 0.05, and the year-two correlation is positive with year2_p_value <= 0.05.
-- Every lag uses the same weeks t (those with D(t) and stars for t-12..t), so the lags are comparable.
-- Rebuilt in full each run: one row per tool, and every test uses the whole history.
{{ config(materialized='table') }}

{% set shuffles = var('lead_lag_shuffles') %}

with weekly as (
    select
        p.tool, p.category, p.week_start, cast(p.new_stars as double) as new_stars,
        100.0 * (p.downloads / nullif(lag(p.downloads) over (partition by p.tool order by p.week_start), 0) - 1)
            as download_change_pct
    from {{ ref('mart_tool_profile') }} as p
    join {{ ref('tools') }} as t using (tool)
    where not t.below_floor and t.github_repo is not null
),

windowed as (
    select
        tool, category, week_start, download_change_pct,
        list(new_stars) over last_13 as stars_last_13,  -- [S(t-12), ..., S(t)]
        count(*) over last_13 as weeks_in_window
    from weekly
    window last_13 as (partition by tool order by week_start range between interval 12 week preceding and current row)
),

series as (
    select tool, category, count(*) as n,
           list(download_change_pct order by week_start) as d,
           list(stars_last_13 order by week_start) as s_windows
    from windowed
    where weeks_in_window = 13 and download_change_pct is not null
    group by tool, category
    having count(*) >= 52
),

lagged as (
    -- One row per tool and lag k: x = S(t-k) and y = D(t) over the same weeks t.
    select s.tool, s.category, s.n, k.lag_weeks, s.d as y,
           list_transform(s.s_windows, lambda w: w[13 - k.lag_weeks]) as x
    from series as s
    cross join (select unnest(range(13)) as lag_weeks) as k
),

scored as (
    select *,
           list_avg(x) as x_mean, list_stddev_samp(x) as x_sd,
           list_avg(y) as y_mean, list_stddev_samp(y) as y_sd,
           {{ list_corr('list_slice(x, 1, 52)', 'list_slice(y, 1, 52)') }} as year1_correlation
    from lagged
),

per_tool as (
    -- Both series must vary at every lag (a constant series has no correlation).
    select
        tool, category, n,
        list(list_transform(x, lambda v: (v - x_mean) / x_sd) order by lag_weeks) as zx,
        list_transform(any_value(y), lambda v: (v - any_value(y_mean)) / any_value(y_sd)) as zy,
        list(x order by lag_weeks) as xs,
        any_value(y) as y,
        arg_max(lag_weeks, year1_correlation) as year1_best_lag
    from scored
    group by tool, category, n
    having min(x_sd) > 0 and min(y_sd) > 0
),

observed as (
    select *, list_transform(zx, lambda x: list_inner_product(x, zy) / (n - 1)) as correlations
    from per_tool
),

shuffles as (
    -- Reproducible random orderings of 1..max(n): sort positions by a hash of (shuffle, position). Restricting one
    -- to the positions <= n gives a uniformly random ordering of 1..n for a shorter series.
    select s.shuffle, list_grade_up(list_transform(range(m.max_n), lambda i: hash(s.shuffle, i))) as positions
    from (select max(n) as max_n from per_tool) as m
    cross join range({{ shuffles }}) as s(shuffle)
),

null_counts as (
    select
        o.tool,
        sum(case when list_max(list_transform(o.zx, lambda x: list_inner_product(x,
                list_select(o.zy, list_filter(r.positions, lambda i: i <= o.n))))) / (o.n - 1)
            >= list_max(o.correlations) - 1e-9 then 1 else 0 end) as shuffles_as_extreme
    from observed as o
    cross join shuffles as r
    group by o.tool
),

tested as (
    select
        o.tool, o.category, o.n,
        list_position(o.correlations, list_max(o.correlations)) - 1 as best_lag_weeks,
        list_max(o.correlations) as best_correlation,
        o.correlations[1] as correlation_lag_0,
        (1.0 + c.shuffles_as_extreme) / ({{ shuffles }} + 1) as p_value,
        o.year1_best_lag,
        o.n - 52 as year2_weeks,
        case when o.n - 52 >= 13 then {{ list_corr('list_slice(o.xs[o.year1_best_lag + 1], 53, o.n)',
                                                   'list_slice(o.y, 53, o.n)') }} end as year2_correlation
    from observed as o
    join null_counts as c using (tool)
),

adjusted as (
    select
        *,
        p_value * count(*) over () / row_number() over (order by p_value) as bh_raw,
        case when year2_correlation is not null
            then {{ normal_sf('atanh(least(year2_correlation, 0.999999)) * sqrt(year2_weeks - 3)') }} end
            as year2_p_value
    from tested
)

select
    tool,
    category,
    n as weeks_used,
    best_lag_weeks,
    round(best_correlation, 3) as best_correlation,
    round(correlation_lag_0, 3) as correlation_lag_0,
    round(p_value, 5) as p_value,
    round(least(1.0, min(bh_raw) over (order by p_value desc rows between unbounded preceding and current row)), 5)
        as q_value,
    year1_best_lag,
    year2_weeks,
    round(year2_correlation, 3) as year2_correlation,
    round(year2_p_value, 5) as year2_p_value,
    least(1.0, min(bh_raw) over (order by p_value desc rows between unbounded preceding and current row)) <= 0.05
        and coalesce(year2_correlation > 0 and year2_p_value <= 0.05, false) as passes
from adjusted
