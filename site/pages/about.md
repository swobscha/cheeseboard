---
title: About
sidebar_position: 8
---

cheeseboard tracks how developers adopt Python tools: which ones are gaining share, which are fading, and which
packages new projects build on. It covers over a thousand tools in 10 categories and refreshes every Monday.

It is a portfolio project by [samwobschall.dev](https://samwobschall.dev/).

## Data

- **Downloads** come from PyPI's download logs, through ClickPy's public ClickHouse server.
- **GitHub stars** come from the GitHub REST API.
- **Dependencies** come from PyPI's package metadata on BigQuery.

Downloads aren't users: CI pipelines reinstall packages all the time, so read the numbers as relative adoption, not
headcounts. The full method and its caveats are under **Methodology** at the bottom of the [Overview](/).

## How it's built

Small Python scripts extract one week at a time, dbt and DuckDB turn that into tested tables, and this
[Evidence](https://evidence.dev/) site queries them in your browser. A GitHub Actions workflow runs the whole thing
every week. The code, metric definitions and design decisions are on
[GitHub](https://github.com/swobscha/cheeseboard).
