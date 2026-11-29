{% macro country_codes() %}
    {#- Lower-case two-letter codes from the `countries` seed, e.g. ['ca', 'us']. They name the per-country columns
        of the ClickPy extract (`ca_downloads`, `ca_mirror`, ...). A model that calls this needs the line
        `-- depends_on: {{ ref('countries') }}` so dbt builds the seed first. -#}
    {% if execute %}
        {% set result = run_query("select lower(country_code) from " ~ ref('countries') ~ " order by 1") %}
        {{ return(result.columns[0].values() | list) }}
    {% endif %}
    {{ return([]) }}
{% endmacro %}
