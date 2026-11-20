# Metrics

Metric definitions are added in M2 (downloads, share, momentum) and M3 (GitHub metrics, lead-lag).

## Source definitions

- **Download:** one file download recorded in PyPI's logs, as aggregated by ClickPy. It includes CI and automated
  installs, so it measures installs, not people.
- **Mirror installer:** a download made by a package mirror (Nexus, bandersnatch, devpi, Artifactory). These are
  excluded from adoption metrics.
