"""Find candidate tools for the coverage-based tool list. Each step saves Parquet to data/raw/candidates/.

  python extract/find_candidates.py universe          # ClickPy: every PyPI package with >= 2,000 downloads in Oct 2026
  python extract/find_candidates.py metadata          # BigQuery: summary, topic classifiers and GitHub URL of each
                                                      #   matching package's latest release since 2025
  python extract/find_candidates.py codeps            # BigQuery: dependencies declared next to each category's tracked
                                                      #   packages in 2026 releases (extras included)
  python extract/find_candidates.py weekly NAMES.txt  # ClickPy: median weekly downloads, last 4 complete weeks
  python extract/find_candidates.py countries         # ClickPy: tracked downloads by country, last 13 weeks
                                                      #   (picks the top 10 in dbt/seeds/countries.csv)

BigQuery queries go through pypi_releases.run_query (dry run, 20 GB cap, logged to docs/costs.md).
ClickPy queries go through clickpy.run, which sleeps through the hourly quota.
"""
import csv
import datetime as dt
import sys

import pyarrow as pa
import pyarrow.parquet as pq
from google.cloud import bigquery

import clickpy
import pypi_releases
from github_common import ROOT, last_complete_weeks, week_bounds

OUT = ROOT / "data" / "raw" / "candidates"
UNIVERSE_PARTS = 3  # split so no single result exceeds ClickPy's 60,000 rows an hour

UNIVERSE_SQL = """
SELECT project, sum(count) AS downloads_month
FROM pypi.pypi_downloads_per_month
WHERE month = %(month)s
GROUP BY project
HAVING downloads_month >= %(min)s AND modulo(cityHash64(project), %(parts)s) = %(part)s
"""

WEEKLY_SQL = """
SELECT project, median(w) AS median_weekly, count() AS weeks
FROM (
    SELECT project, toMonday(date) AS wk, sum(count) AS w
    FROM pypi.pypi_downloads_per_day
    WHERE project IN %(names)s AND date BETWEEN %(start)s AND %(end)s
    GROUP BY project, wk
)
GROUP BY project
"""

COUNTRY_SQL = """
SELECT country_code, sum(count) AS downloads
FROM pypi.pypi_downloads_per_day_by_version_by_installer_by_type_by_country
WHERE project IN %(names)s AND date BETWEEN %(start)s AND %(end)s AND installer NOT IN %(mirrors)s
GROUP BY country_code
"""

# Summary keywords and classifiers that hint at one of the 10 categories (deliberately broad: downloads and a
# manual review narrow it down).
KEYWORDS = (r"dataframe|data frame|query engine|sql engine|olap|labell?ed array|web framework|micro-?framework|"
            r"asgi|wsgi|api framework|http client|http library|http request|requests|curl|command[- ]line|\bcli\b|"
            r"terminal|progress bar|argument pars|argparse|\btui\b|prompt|workflow|orchestrat|pipeline|task queue|"
            r"job queue|scheduler|\bdag|\bllm|language model|\bagents?\b|openai|anthropic|gemini|generative ai|"
            r"machine learning|deep learning|neural network|gradient boost|forecast|\bnlp\b|natural language|"
            r"hyperparameter|experiment tracking|automl|plot|chart|visuali[sz]|validat|serializ|schema|dataclass|"
            r"type[- ]check|data quality|\btest|mock|fixture|fake data|load test|property-based|coverage|"
            r"browser automation")
CLASSIFIERS = (r"^(Topic :: Software Development :: Testing|Framework :: Pytest|Topic :: Scientific/Engineering :: "
               r"(Visualization|Artificial Intelligence)|Framework :: Matplotlib|Topic :: Internet :: WWW/HTTP|"
               r"Topic :: Software Development :: Libraries :: Application Frameworks|Topic :: Terminals|"
               r"Topic :: System :: Distributed Computing|Framework :: (Celery|Apache Airflow|Dagster))")

METADATA_SQL = r"""
WITH latest AS (
  SELECT LOWER(REGEXP_REPLACE(name, r'[-_.]+', '-')) AS package,
         ARRAY_AGG(STRUCT(summary, classifiers, project_urls) ORDER BY upload_time DESC LIMIT 1)[OFFSET(0)] AS m
  FROM `bigquery-public-data.pypi.distribution_metadata`
  WHERE upload_time >= TIMESTAMP '2025-01-01'
  GROUP BY package
)
SELECT package,
       m.summary AS summary,
       ARRAY(SELECT c FROM UNNEST(m.classifiers) AS c WHERE REGEXP_CONTAINS(c, @classifiers)) AS topic_classifiers,
       (SELECT REGEXP_EXTRACT(u, r'github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)') FROM UNNEST(m.project_urls) AS u
        WHERE REGEXP_CONTAINS(u, r'github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+') LIMIT 1) AS github_repo
FROM latest
WHERE REGEXP_CONTAINS(LOWER(IFNULL(m.summary, '')), @keywords)
   OR EXISTS (SELECT 1 FROM UNNEST(m.classifiers) AS c WHERE REGEXP_CONTAINS(c, @classifiers))
"""

CODEPS_SQL = r"""
WITH rel AS (
  SELECT LOWER(REGEXP_REPLACE(name, r'[-_.]+', '-')) AS package,
         ARRAY_AGG(STRUCT(requires_dist) ORDER BY upload_time DESC LIMIT 1)[OFFSET(0)].requires_dist AS requires_dist
  FROM `bigquery-public-data.pypi.distribution_metadata`
  WHERE upload_time >= TIMESTAMP '2026-01-01'
  GROUP BY package
),
deps AS (
  SELECT package,
    ARRAY(SELECT DISTINCT LOWER(REGEXP_REPLACE(REGEXP_EXTRACT(d, r'^\s*([A-Za-z0-9][A-Za-z0-9._-]*)'), r'[-_.]+', '-'))
          FROM UNNEST(requires_dist) AS d) AS dep_names  -- extras included: test and dev extras show ecosystems
  FROM rel
),
tracked AS (
  SELECT name, category FROM UNNEST(@names) AS name WITH OFFSET AS i JOIN UNNEST(@categories) AS category WITH OFFSET AS j
  ON i = j
),
package_category AS (
  SELECT DISTINCT d.package, t.category
  FROM deps AS d, UNNEST(d.dep_names) AS x JOIN tracked AS t ON t.name = x
)
SELECT pc.category, x AS dep, COUNT(DISTINCT pc.package) AS dependents
FROM package_category AS pc JOIN deps AS d USING (package), UNNEST(d.dep_names) AS x
WHERE x IS NOT NULL
GROUP BY pc.category, dep
QUALIFY ROW_NUMBER() OVER (PARTITION BY pc.category ORDER BY dependents DESC) <= 400
"""


def universe():
    ch = clickpy.client()
    OUT.mkdir(parents=True, exist_ok=True)
    for part in range(UNIVERSE_PARTS):
        path = OUT / f"universe_{part}.parquet"
        if path.exists():
            continue  # resume: this part is done
        params = {"month": dt.date(2026, 10, 1), "min": 2000, "parts": UNIVERSE_PARTS, "part": part}
        table = clickpy.run(ch.query_arrow, UNIVERSE_SQL, parameters=params)
        pq.write_table(table, path)
        print(f"universe part {part}: {table.num_rows} packages", flush=True)


def metadata():
    params = [bigquery.ScalarQueryParameter("keywords", "STRING", KEYWORDS),
              bigquery.ScalarQueryParameter("classifiers", "STRING", CLASSIFIERS)]
    table = pypi_releases.run_query(pypi_releases.client(), METADATA_SQL, params,
                                    "`distribution_metadata` candidate discovery: latest summary and classifiers since 2025")
    pq.write_table(table, OUT / "metadata.parquet")


def codeps():
    with open(ROOT / "dbt" / "seeds" / "tools.csv", newline="", encoding="utf-8") as f:
        category = {r["tool"]: r["category"] for r in csv.DictReader(f)}
    with open(clickpy.PACKAGES_CSV, newline="", encoding="utf-8") as f:
        rows = [(r["pypi_name"], category[r["tool"]]) for r in csv.DictReader(f)]
    params = [bigquery.ArrayQueryParameter("names", "STRING", [n for n, _ in rows]),
              bigquery.ArrayQueryParameter("categories", "STRING", [c for _, c in rows])]
    table = pypi_releases.run_query(pypi_releases.client(), CODEPS_SQL, params,
                                    "`distribution_metadata` candidate discovery: co-dependencies of tracked tools, 2026")
    pq.write_table(table, OUT / "codeps.parquet")


def weekly(names_file):
    names = sorted({n.strip() for n in open(names_file, encoding="utf-8") if n.strip()})
    weeks = last_complete_weeks(4)
    start, end = week_bounds(weeks[0])[0], week_bounds(weeks[-1])[1]
    ch, parts = clickpy.client(), []
    for i in range(0, len(names), 3000):  # keeps the query under ClickPy's 256 KB query-size limit
        parts.append(clickpy.run(ch.query_arrow, WEEKLY_SQL,
                                 parameters={"names": names[i:i + 3000], "start": start, "end": end}))
    table = pa.concat_tables(parts)
    pq.write_table(table, OUT / "weekly.parquet")
    print(f"weekly downloads {weeks[0]}..{weeks[-1]}: {table.num_rows} of {len(names)} packages", flush=True)


def countries():
    """Downloads by country over the last 13 complete weeks for the tracked packages, mirrors excluded."""
    with open(clickpy.PACKAGES_CSV, newline="", encoding="utf-8") as f:
        names = sorted({r["pypi_name"] for r in csv.DictReader(f)})
    weeks = last_complete_weeks(13)
    start, end = week_bounds(weeks[0])[0], week_bounds(weeks[-1])[1]
    ch, parts = clickpy.client(), []
    for i in range(0, len(names), 100):  # by-country rows are many: small chunks stay under 1B rows read
        parts.append(clickpy.run(ch.query_arrow, COUNTRY_SQL, parameters={
            "names": names[i:i + 100], "start": start, "end": end, "mirrors": clickpy.MIRRORS}))
    table = pa.concat_tables(parts).group_by("country_code").aggregate([("downloads", "sum")])
    table = table.rename_columns(["country_code", "downloads"]).sort_by([("downloads", "descending")])
    pq.write_table(table, OUT / "countries.parquet")
    print(f"countries {weeks[0]}..{weeks[-1]}: {table.num_rows}", flush=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    if sys.argv[1] == "weekly":
        weekly(sys.argv[2])
    else:
        {"universe": universe, "metadata": metadata, "codeps": codeps, "countries": countries}[sys.argv[1]]()
