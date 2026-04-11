# forest-cover-lep

Calculates annual woodland cover (hectares) within the West of England LEP boundary — including North Somerset — using National Forest Inventory (NFI) data from the Forestry Commission.

This does not include [Trees Outside Woodland](https://environment.data.gov.uk/dataset/9c41b3c6-2453-44f6-9900-e7821f1a1072) which has only been published in one year (2025) so is not amenable to constructing time series data from.

## Overview

The script queries the NFI ArcGIS FeatureServer API year-by-year, clips the downloaded features to the exact LEP polygon, and aggregates area in hectares. It produces a two-column CSV (`Year`, `Hectares`) suitable for reporting or trend analysis.

**Output**: `data/output/forest_cover_lep.csv`  
**Coverage**: 2022, 2023, 2024  
**LEP area**: ~139,000 ha (West of England + North Somerset)  
**Woodland cover**: ~10,600 ha (~7.6% of LEP area, stable year-on-year)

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

1. Read `lep_boundary_4326.geojson` and derive a bounding box for spatial queries
2. Download NFI woodland features for each year (paginated) → `data/raw/`
3. Clip features to the LEP polygon → `data/clipped/`
4. Calculate area (reprojected to EPSG:27700) and aggregate to hectares
5. Print a validation table (% of LEP, year-on-year change)
6. Write `data/output/forest_cover_lep.csv`

## Data Sources

| Source | Details |
|--------|---------|
| NFI FeatureServer | Forestry Commission ArcGIS REST API — one service per year |
| LEP boundary | `lep_boundary_4326.geojson` — single polygon, EPSG:4326 |

Service names queried:

| Year | Service |
|------|---------|
| 2022 | `National_Forest_Inventory_England_2022` |
| 2023 | `National_Forest_Estate_England_2023` ¹ |
| 2024 | `National_Forest_Inventory_England_2024` |

¹ The 2023 dataset page is titled "National Forest Inventory England 2023" but the underlying ArcGIS service name uses "Estate" rather than "Inventory" — a Forestry Commission inconsistency. The schema and `CATEGORY` field are identical to the other years.

## Directory Structure

```
R/
  nfi_forest_cover.R    # Main script
data/
  raw/                  # Raw GeoJSON downloads, one file per year
  clipped/              # Features clipped to LEP polygon
  output/               # Final CSV
lep_boundary_4326.geojson
```

## Output

```
Year,Hectares
2022,10632.1
2023,10632.6
2024,10657.1
```
