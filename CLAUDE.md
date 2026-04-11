# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Goal

Calculate the annual extent of forest cover (in hectares) within the West of England LEP (Local Enterprise Partnership, including North Somerset) using National Forest Inventory (NFI) data from the Forestry Commission. Output: a CSV with two columns — `Year`, `Hectares`.

## Tech Stack

- **R 4.5** — all data processing and API calls (no Python)
- **Key packages**: `sf`, `httr2`, `tidyverse`, `purrr`
- Use `purrr` for iteration (not `*apply` or `for` loops)
- Use roxygen-style comments (`#'`) for all functions
- Use the `/tidyverse-patterns` skill for modern tidyverse idioms
- Use `btw` MCP for R syntax enquiry

## Data Sources

- **NFI FeatureServer** (ArcGIS REST API, 2022-2024): one service per year, e.g. `National_Forest_Inventory_England_2022`
  - Base URL pattern: `https://services2.arcgis.com/mHXjwgl3OARRqqD4/arcgis/rest/services/National_Forest_Inventory_England_{YEAR}/FeatureServer/0/query`
  - Spatial filter via `geometry` (envelope in EPSG:4326), `geometryType=esriGeometryEnvelope`, `inSR=4326`, `outSR=4326`, `f=geojson`
  - Handle pagination (`resultOffset`, `resultRecordCount`; check `exceededTransferLimit` in response)
- **NFI Shapefiles** (2019-2021): national-extent shapefiles in `data/raw/` subfolders, EPSG:27700. Cropped to LEP bbox in native CRS before transforming to 4326.
- **Trees Outside Woodland (TOW)**: `data/raw/FR_TOW_V1_South_West.gdb` — Esri geodatabase (~2.1 GB, EPSG:27700) covering the South West region. Single year (2025). Processed by a separate script (`R/tow_cover.R`).
- **LEP boundary**: `lep_boundary_4326.geojson` — single polygon, EPSG:4326

## Workflow / Suggested Structure

1. Derive bounding box from `lep_boundary_4326.geojson` to construct spatial API queries.
2. Read historic shapefiles (2019-2021): filter to `CATEGORY='Woodland'`, crop to LEP bbox in EPSG:27700, transform to 4326.
3. Download NFI data (2022-2024) year-by-year via API, clipped to bounding box, with pagination. Save raw GeoJSON per year under `data/raw/`.
4. Merge both data sources into a single named list.
5. Clip all features to the exact LEP polygon boundary (`sf::st_intersection`). Save clipped datasets under `data/clipped/`.
6. Calculate area (`sf::st_area`) for each year; aggregate to hectares.
7. Validate: forest cover should be roughly 7-8% of LEP area and stable year-on-year.
8. Export final `data/output/forest_cover_lep.csv`.

## Key Spatial Notes

- All data should remain in **EPSG:4326** throughout (API returns 4326, LEP boundary is 4326).
- For area calculations, reproject to a metre-based CRS (e.g. EPSG:27700 British National Grid) before calling `st_area`.

## Scripts

| Script | Purpose | Output |
|--------|---------|--------|
| `R/nfi_forest_cover.R` | NFI woodland cover (2019-2024) | `data/output/forest_cover_lep.csv` |
| `R/tow_cover.R` | Trees Outside Woodland (2025) | `data/output/tow_cover_lep.csv` |
