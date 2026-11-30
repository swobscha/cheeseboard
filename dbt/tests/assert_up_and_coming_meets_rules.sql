-- Fails for any row whose `qualifies` flag disagrees with the rules: growth at least 2 times the rest of the
-- category's (or nothing a year ago), at least 9 of 13 weeks beating the year before, a current 13-week median of
-- at least 5,000, a year-ago median under 100,000, and no sudden jump in the window.
select *
from {{ ref('mart_up_and_coming') }}
where qualifies <> (
    (median_13wk_year_ago = 0 or median_13wk >= 2 * category_ratio * median_13wk_year_ago)
    and weeks_beating_year_ago >= 9 and median_13wk >= 5000 and median_13wk_year_ago < 100000
    and jump_week is null
)
