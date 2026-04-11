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

- **NFI FeatureServer** (ArcGIS REST API): one service per year, e.g. `National_Forest_Inventory_England_2022`
  - Base URL pattern: `https://services2.arcgis.com/mHXjwgl3OARRqqD4/arcgis/rest/services/National_Forest_Inventory_England_{YEAR}/FeatureServer/0/query`
  - Spatial filter via `geometry` (envelope in EPSG:4326), `geometryType=esriGeometryEnvelope`, `inSR=4326`, `outSR=4326`, `f=geojson`
  - Handle pagination (`resultOffset`, `resultRecordCount`; check `exceededTransferLimit` in response)
- **LEP boundary**: `lep_boundary_4326.geojson` — single polygon, EPSG:4326

## Workflow / Suggested Structure

1. Derive bounding box from `lep_boundary_4326.geojson` to construct spatial API queries.
2. Download NFI data year-by-year, clipped to bounding box, with pagination. Save raw GeoJSON per year under `data/raw/`.
3. Clip downloaded features to the exact LEP polygon boundary (`sf::st_intersection`). Save clipped datasets under `data/clipped/`.
4. Calculate area (`sf::st_area`) for each year; aggregate to hectares.
5. Validate: forest cover should be roughly 11–15 % of LEP area and stable year-on-year.
6. Export final `data/output/forest_cover_lep.csv`.

## Key Spatial Notes

- All data should remain in **EPSG:4326** throughout (API returns 4326, LEP boundary is 4326).
- For area calculations, reproject to a metre-based CRS (e.g. EPSG:27700 British National Grid) before calling `st_area`.

## Active Plan

- [NFI Forest Cover Implementation](~/.claude/plans/melodic-giggling-wreath.md) — API download, clip, area calc for 2022-2024
