# forest-cover-lep

Calculates annual woodland cover (hectares) within the West of England LEP boundary — including North Somerset — using National Forest Inventory (NFI) data from the Forestry Commission.

A separate script processes [Trees Outside Woodland](https://environment.data.gov.uk/dataset/9c41b3c6-2453-44f6-9900-e7821f1a1072) (TOW) data, which has only been published for one year (2025) and so is not suitable for time series analysis.

## Overview

The script reads historic NFI shapefiles (2019-2021) and queries the NFI ArcGIS FeatureServer API (2022-2024), clips all features to the exact LEP polygon, and aggregates area in hectares. It produces a two-column CSV (`Year`, `Hectares`) suitable for reporting or trend analysis.

**Output**: `data/output/forest_cover_lep.csv`  
**Coverage**: 2019-2024  
**LEP area**: ~139,000 ha (West of England + North Somerset)  
**Woodland cover**: ~10,620-10,660 ha (~7.6% of LEP area, stable year-on-year)

## Prerequisites

- R 4.5+
- Packages: `sf`, `httr2`, `tidyverse`

Install packages if needed:

```r
install.packages(c("sf", "httr2", "tidyverse"))
```

## Usage

Run from the project root:

```bash
Rscript R/nfi_forest_cover.R
```

The script will:

1. Read `lep_boundary_4326.geojson` and derive bounding boxes for spatial queries
2. Read historic NFI shapefiles (2019-2021) from `data/raw/` subfolders, filter to woodland, crop to LEP bbox in EPSG:27700
3. Download NFI woodland features for 2022-2024 via API (paginated) → `data/raw/`
4. Clip all features to the LEP polygon → `data/clipped/`
5. Calculate area (reprojected to EPSG:27700) and aggregate to hectares
6. Print a validation table (% of LEP, year-on-year change)
7. Write `data/output/forest_cover_lep.csv`

## Data Sources

| Source | Years | Details |
|--------|-------|---------|
| NFI Shapefiles | 2019-2021 | National-extent shapefiles in `data/raw/` subfolders, EPSG:27700 |
| NFI FeatureServer | 2022-2024 | Forestry Commission ArcGIS REST API — one service per year |
| LEP boundary | — | `lep_boundary_4326.geojson` — single polygon, EPSG:4326 |

API service names queried:

| Year | Service |
|------|---------|
| 2022 | `National_Forest_Inventory_England_2022` |
| 2023 | `National_Forest_Estate_England_2023` ¹ |
| 2024 | `National_Forest_Inventory_England_2024` |

¹ The 2023 dataset page is titled "National Forest Inventory England 2023" but the underlying ArcGIS service name uses "Estate" rather than "Inventory" — a Forestry Commission inconsistency. The schema and `CATEGORY` field are identical to the other years.

## Trees Outside Woodland

TOW is a separate Forestry Commission dataset covering individual trees and small groups of trees that fall outside the NFI woodland definition. It is processed independently because it uses a different source (Esri geodatabase rather than shapefiles/API) and only has a single year of data.

**Output**: `data/output/tow_cover_lep.csv`
**Coverage**: 2025 only
**TOW cover**: ~10,182 ha (~7.3% of LEP area)
**Combined tree cover (NFI + TOW)**: ~20,838 ha (~15.0% of LEP area)

Run from the project root:

```bash
Rscript R/tow_cover.R
```

The script will:

1. Read `lep_boundary_4326.geojson` and derive bounding box in EPSG:27700
2. Read the TOW geodatabase (`data/raw/FR_TOW_V1_South_West.gdb`), crop to LEP bbox
3. Clip features to the exact LEP polygon → `data/clipped/tow_2025_clipped.geojson`
4. Calculate area (reprojected to EPSG:27700) and aggregate to hectares
5. Print validation (% of LEP, comparison with NFI woodland)
6. Write `data/output/tow_cover_lep.csv`

| Source | Years | Details |
|--------|-------|---------|
| TOW Geodatabase | 2025 | `data/raw/FR_TOW_V1_South_West.gdb`, EPSG:27700, South West region |

## Directory Structure

```
R/
  nfi_forest_cover.R    # NFI woodland cover script
  tow_cover.R           # Trees Outside Woodland script
data/
  raw/                  # Historic shapefiles, API GeoJSON downloads, TOW geodatabase
  clipped/              # Features clipped to LEP polygon
  output/               # Final CSVs
  input/
    lep_boundary_4326.geojson
```

## Output

`forest_cover_lep.csv` — NFI woodland:

```
Year,Hectares
2019,10623.2
2020,10621.2
2021,10619.6
2022,10632.1
2023,10632.9
2024,10656.6
```

`tow_cover_lep.csv` — Trees Outside Woodland:

```
Year,Hectares
2025,10181.8
```
