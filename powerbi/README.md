# Early signals of tool adoption (Power BI)

A Power BI report on cheeseboard's data. It asks one question: when developers build on a Python tool more than its
downloads suggest, does its download share catch up?

**Often, yes.** Over five half-year windows, these "challengers" gained download share 62% of the time, against 42%
for other non-leading tools. They were ahead in every window.

![Finding page: 62.3% of challengers gained download share, against 42.2% of other non-leaders](img/finding.jpg)

## How it works

- **Download share:** a tool's share of downloads among the tools in its subcategory.
- **Dependency share:** of the PyPI packages released in a month that depend on at least one tool in the subcategory,
  the % that depend on this one.
- **Gap:** dependency share minus download share.
- **Challenger:** not the subcategory's download leader, and a gap of at least 5 points.

The test flags challengers in one quarter, then checks whether their download share is higher two quarters later. It
uses complete quarters only: flagged from Q1 2025 to Q1 2026, checked from Q3 2025 to Q3 2026.

| Flagged in | Challengers that gained share | Other non-leaders that gained share |
|---|---|---|
| 2025 Q1 | 64.8% | 46.4% |
| 2025 Q2 | 59.7% | 49.0% |
| 2025 Q3 | 57.1% | 40.2% |
| 2025 Q4 | 65.8% | 38.0% |
| 2026 Q1 | 64.2% | 37.9% |
| **All** | **62.3%** (363 cases, 122 tools) | **42.2%** (3,767 cases, 826 tools) |

[`checks.sql`](checks.sql) tests two simpler explanations. Challengers did better at every starting size, and also
among tools that were already growing (74% against 46%).

## Limits

- It is a shortlist, not a forecast: 38% of challengers did not gain share.
- The typical gain is small. The median is 0.3 points; a few large gains pull the average up to 1.8.
- The windows overlap and many tools appear in more than one, so they are not five independent tests.
- A package can depend on several tools, so dependency shares add up to more than 100% while download shares add up to
  100%. The gap is a signal, not a like-for-like difference.
- Some categories have few dependent packages, so their dependency shares are rough. Guardrails had nine in November 2026.
- It shows a pattern, not a cause.

## Current challengers

HTTPX is a clear example: 48% dependency share against 24% of HTTP client downloads (November 2026 dependencies,
downloads from October 1 to the week of December 7, 2026).

![Current challengers by subcategory](img/challengers.jpg)

## The model

A star schema: four fact tables (category share, dependency share, momentum, country share) and three dimensions
(tool, date, region), loaded with Power Query from the Parquet marts in this repo.

![Model view](img/model.jpg)

## Open it

Open `cheeseboard.pbip` in Power BI Desktop (free, Windows) and click Refresh. The data comes from the public marts on
GitHub, so no account is needed. Figures for the current quarter change with each weekly update.
