---
title: Dependency share
sidebar_position: 4
---

<script>
    import { highlightSeries, timeChart } from '$lib/chartOptions.js';
    import LoadingText from '$lib/LoadingText.svelte';
    // Category then subcategory: when the category changes, the subcategory picker is rebuilt (see {#key} below) with
    // the new category's largest subcategory as its default. Evidence would restore the old choice into the rebuilt
    // picker, so it is forgotten here first: edited in place in inputs_store (Evidence's page input store), since
    // update() would replace Evidence's inputs object with a plain copy.
    let lastCategory;
    $: if (browser && inputs.category?.value !== lastCategory) {
        const saved = get(inputs_store).subcategory;
        if (lastCategory !== undefined && saved) saved.rawValues = [];
        lastCategory = inputs.category?.value;
    }
</script>

```sql categories
-- Categories with dependency share.
select distinct category from tracker.dependency_share order by category
```

```sql subcategories
-- The chosen category's subcategories, most dependent packages first.
select subcategory, max(subcategory_dependents) as dependents
from tracker.dependency_share
where category = '${inputs.category.value}' and grain = 'quarter'
group by subcategory
order by dependents desc
```

```sql largest_subcategory
-- Each category's subcategory with the most dependent packages: the subcategory picker's default. It uses no
-- input, so it is ready as soon as the page loads.
select category, arg_max(subcategory, dependents) as subcategory
from (select category, subcategory, max(subcategory_dependents) as dependents
      from tracker.dependency_share where grain = 'quarter' group by all)
group by category
```

What package authors build on. Of the PyPI packages released in a period that declare a dependency on at least
one tool of a subcategory (tools that do the same job), the share that depend on each tool. Each package counts
once, whatever its downloads.

<div class="controls">
<div class="control">
<span class="control-label">Category</span>
<Dropdown data={categories} name=category value=category defaultValue="HTTP clients"/>
</div>
<div class="control">
<span class="control-label">Subcategory</span>
<!-- Rebuilt when the category changes, starting on its largest subcategory (see the script at the top). -->
{#key inputs.category.value}
<Dropdown data={subcategories} name=subcategory value=subcategory order="dependents desc" defaultValue={largest_subcategory.find((r) => r.category === inputs.category.value)?.subcategory ?? 'HTTP clients'}/>
{/key}
</div>
<div class="control">
<span class="control-label">Time grain</span>
<ButtonGroup name=grain>
    <ButtonGroupItem valueLabel="Week" value="week"/>
    <ButtonGroupItem valueLabel="Month" value="month"/>
    <ButtonGroupItem valueLabel="Quarter" value="quarter" default/>
</ButtonGroup>
</div>
<!-- A check for other categories only: in AI/LLM SDKs every dependent package uses an AI SDK, so leaving them out
     would leave nothing. -->
{#if inputs.category.value !== 'AI/LLM SDKs'}
<div class="control">
<span class="control-label">Packages built on an AI SDK (OpenAI, Anthropic, …)</span>
<ButtonGroup name=ai>
    <ButtonGroupItem valueLabel="Include" value="in" default/>
    <ButtonGroupItem valueLabel="Leave out" value="out"/>
</ButtonGroup>
</div>
{/if}
</div>

```sql deps
-- The subcategory's dependency share at the chosen grain, with or without packages that also depend on an AI/LLM
-- SDK (always with them in the AI/LLM SDKs category, where the toggle is hidden).
with c as (
    select '${inputs.ai}' = 'out' and '${inputs.category.value}' != 'AI/LLM SDKs' as no_ai
)
select tool, period, period_start, is_complete,
       case when (select no_ai from c) then dependents_no_ai else dependents end as dependents,
       case when (select no_ai from c) then subcategory_dependents_no_ai else subcategory_dependents end
           as subcategory_dependents,
       case when (select no_ai from c) then dependent_pct_no_ai else dependent_pct end as dependent_pct
from tracker.dependency_share
where subcategory = '${inputs.subcategory.value}' and grain = '${inputs.grain}'
```

## Over time

```sql dependency_over_time
-- % of the subcategory's dependent packages that depend on each tool, per period; tools that never reach 1% are left out.
with s as (
    select * from ${deps} where dependent_pct is not null
)
select period_start, tool, dependent_pct / 100.0 as dependent_share, dependents
from s
where tool in (select tool from s group by tool having max(dependent_pct) >= 1)
order by period_start
```

<LineChart data={dependency_over_time} x=period_start y=dependent_share series=tool yFmt=pct0 chartAreaHeight=380 title="Share of dependent packages, {inputs.subcategory.value}" echartsOptions={timeChart('pct')} seriesOptions={highlightSeries}/>

## Latest period

```sql latest
-- Every tool's dependents in the latest complete period.
with s as (
    select * from ${deps} where dependent_pct is not null
)
select tool, period, dependents, subcategory_dependents, dependent_pct / 100.0 as dependent_share,
       '/tools?tool=' || regexp_replace(lower(tool), '[^a-z0-9]+', '-', 'g') as link
from s
where period = (select max(period) from s where is_complete)
order by dependents desc
```

```sql latest_chart
-- The same, without tools under 1%.
select * from ${latest} where dependent_share >= 0.01
```

```sql latest_table
-- The same, without tools under 0.1%, and how many of those there are.
select *, (select count(*) from ${latest} where dependent_share < 0.001) as hidden
from ${latest}
where dependent_share >= 0.001
```

{#if latest.ready}

In <Value data={latest} column=period/>, <Value data={latest} column=subcategory_dependents fmt=num0/> released
packages depended on at least one tool in {inputs.subcategory.value}; <Value data={latest} column=dependent_share fmt=pct1/> of them
on **<Value data={latest} column=tool/>**.

{:else}
<LoadingText/>
{/if}

<BarChart data={latest_chart} x=tool y=dependent_share swapXY=true yFmt=pct1 sort=false chartAreaHeight=360 title="Share of dependent packages, {inputs.subcategory.value}"/>

<DataTable data={latest_table} link=link search=true rows=15>
    <Column id=tool/>
    <Column id=dependents title="Dependent packages" fmt=num0/>
    <Column id=dependent_share title="Share of dependents" fmt=pct1/>
</DataTable>

{#if latest_table[0]?.hidden > 0}

Tools under 0.1% of dependents are not listed: <Value data={latest_table} column=hidden/> of them.

{/if}

<Details title="Notes and caveats">

- **Unweighted.** A package with ten downloads counts as much as one with ten million, so this measures what
  authors build on, not install volume. Compare it with the download-based Market share.
- **Not exclusive.** A package depending on both Requests and HTTPX counts for both, so a subcategory's shares add up
  to more than 100%. That's why there are no pie or stacked charts here.
- **Only packages that release in the period are seen**, using their latest release in it. Long-stable packages
  that never release are missed, and fast-moving ecosystems (AI SDKs) release more often.
- **AI wrappers lean towards HTTPX.** Packages built on an AI/LLM SDK release often and mostly use HTTPX. Leaving
  them out ("Packages built on an AI SDK: Leave out") moves 2026-Q3 from HTTPX 47.9% vs Requests 45.9% to
  HTTPX 41.7% vs Requests 50.5%. HTTPX's rise holds either way (15% of the rest in 2025-Q1), but its lead depends
  on AI packages. The toggle is hidden for the AI/LLM SDKs category itself, where every package counted uses an AI
  SDK.
- **Month and quarter** count distinct packages released over the whole period (not a median of weeks), so tools
  with few dependents stay stable. Weeks are noisy for smaller tools.
- **Core dependencies only** (`requires_dist` without extras). Optional extras such as `pandas[plot]` are left out.
- **A tool's own packages don't count** as its dependents (langchain-community depending on langchain-core).
- Only choice tools are shown; tools under 1% are left out of the charts but listed in the table.

</Details>
