# Dashboard

Evidence (open-source edition, 40.1.8) site that reads the Parquet marts in `../data/marts/`.

```bash
npm ci
npm run sources   # load ../data/marts/*.parquet into the site
npm run build     # static site in build/
npx serve build   # preview locally
```

Pages live in `pages/`. All tool profiles share one page, `pages/tools/index.md`, with a tool picker; other pages
link to it as `/tools?tool=<slug>`. The sources in `sources/tracker/*.sql` each read one mart.
