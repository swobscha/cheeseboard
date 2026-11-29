{#- Incremental filter for marts with week, month and quarter grains: re-read every week of each month and quarter
    that gains a new week, so those periods are recomputed (delete+insert replaces them by key). -#}
{% macro weeks_to_rebuild() -%}
week in (
    select p.week
    from {{ ref('int_week_periods') }} as p
    join {{ ref('int_week_periods') }} as n using (grain, period)
    where n.week > (select max(period) from {{ this }} where grain = 'week')
)
{%- endmacro %}

{#- Pearson correlation of two equal-length lists of doubles; null when either list is constant. -#}
{% macro list_corr(a, b) -%}
((list_inner_product({{ a }}, {{ b }}) - len({{ a }}) * list_avg({{ a }}) * list_avg({{ b }}))
    / nullif((len({{ a }}) - 1) * list_stddev_samp({{ a }}) * list_stddev_samp({{ b }}), 0))
{%- endmacro %}

{#- Upper tail of the standard normal distribution, 1 - Phi(z) (Abramowitz & Stegun 26.2.17, error < 1e-7). -#}
{% macro normal_sf(z) -%}
{%- set a = "abs(" ~ z ~ ")" -%}
{%- set t = "(1 / (1 + 0.2316419 * " ~ a ~ "))" -%}
{%- set tail = "(exp(-0.5 * " ~ a ~ " * " ~ a ~ ") / sqrt(2 * pi()) * " ~ t ~ " * (0.319381530 + " ~ t ~ " * (-0.356563782 + "
    ~ t ~ " * (1.781477937 + " ~ t ~ " * (-1.821255978 + " ~ t ~ " * 1.330274429)))))" -%}
case when {{ z }} >= 0 then {{ tail }} else 1 - {{ tail }} end
{%- endmacro %}
