---
title: Tool profiles
---

```sql tools
select
    tool,
    category,
    '/tools/' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link,
    downloads,
    share_pct / 100.0 as share,
    momentum_pct / 100.0 as momentum
from tracker.tool_profile
where week = (select max(week) from tracker.tool_profile)
order by category, share desc
```

Pick a tool to see its downloads, share, stars, contributors and releases over time.

<DataTable data={tools} link=link search=true rows=all groupBy=category>
    <Column id=tool/>
    <Column id=downloads title="Weekly downloads" fmt=num0/>
    <Column id=share title="Share of category" fmt=pct1/>
    <Column id=momentum title="Momentum" fmt=pct1 contentType=delta/>
</DataTable>
