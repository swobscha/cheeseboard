-- Fails if a Benjamini-Hochberg q-value is below its p-value, a value is outside 0-1, or a tool passes without
-- q <= 0.05.
select *
from {{ ref('mart_lead_lag') }}
where q_value < p_value - 1e-9 or p_value <= 0 or p_value > 1 or q_value > 1 or (passes and q_value > 0.05)
