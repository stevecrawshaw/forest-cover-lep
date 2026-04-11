library(sf)
library(httr2)
library(tidyverse)

# =============================================================================
# Setup: LEP boundary and bounding box
# =============================================================================

lep_boundary <- sf::st_read("data/input/lep_boundary_4326.geojson", quiet = TRUE)

bbox <- sf::st_bbox(lep_boundary)

# LEP area in hectares (reproject to BNG for metre-based area calculation)
lep_area_ha <- lep_boundary |>
  sf::st_transform(27700) |>
  sf::st_area() |>
  as.numeric() / 10000

cat(sprintf("LEP area: %.0f ha\n", lep_area_ha))

# LEP boundary in BNG (for efficient shapefile cropping in native CRS)
lep_27700 <- sf::st_transform(lep_boundary, 27700)
lep_bbox_27700 <- sf::st_bbox(lep_27700)

# =============================================================================
# API query functions
# =============================================================================

#' Build the base URL for a given NFI service
#'
#' @param service_name Character. ArcGIS FeatureServer service name.
#' @return Character URL string.
build_base_url <- function(service_name) {
  sprintf(
    "https://services2.arcgis.com/mHXjwgl3OARRqqD4/arcgis/rest/services/%s/FeatureServer/0/query",
    service_name
  )
}

#' Fetch one page of NFI features from the ArcGIS FeatureServer
#'
#' @param base_url Character. Full FeatureServer query URL.
#' @param bbox Named numeric vector. Bounding box with xmin/ymin/xmax/ymax.
#' @param where_clause Character. SQL WHERE clause (without WHERE keyword).
#' @param offset Integer. resultOffset for pagination.
#' @param max_records Integer. resultRecordCount per page.
#' @return List with elements `features` (sf or NULL) and `exceeded` (logical).
fetch_page <- function(base_url, bbox, where_clause, offset, max_records) {
  geometry_str <- sprintf(
    "%f,%f,%f,%f",
    bbox["xmin"], bbox["ymin"], bbox["xmax"], bbox["ymax"]
  )

  resp <- httr2::request(base_url) |>
    httr2::req_url_query(
      where              = where_clause,
      geometry           = geometry_str,
      geometryType       = "esriGeometryEnvelope",
      inSR               = "4326",
      outSR              = "4326",
      spatialRel         = "esriSpatialRelIntersects",
      outFields          = "*",
      resultOffset       = offset,
      resultRecordCount  = max_records,
      f                  = "geojson"
    ) |>
    httr2::req_perform()

  body <- httr2::resp_body_string(resp)

  # Parse GeoJSON text into sf object
  features <- tryCatch(
    sf::st_read(body, quiet = TRUE),
    error = \(e) NULL
  )

  # Check if server signalled more records remain
  exceeded <- grepl('"exceededTransferLimit"\\s*:\\s*true', body, ignore.case = TRUE)

  list(features = features, exceeded = exceeded)
}

#' Fetch all NFI features for one year, handling pagination
#'
#' @param service_name Character. ArcGIS FeatureServer service name.
#' @param bbox Named numeric vector. Bounding box with xmin/ymin/xmax/ymax.
#' @param where_clause Character. SQL WHERE clause.
#' @param max_records Integer. Records per API page.
#' @return sf object with all features for this year.
fetch_nfi_year <- function(service_name, bbox, where_clause, max_records) {
  base_url <- build_base_url(service_name)
  pages    <- list()
  offset   <- 0L

  cat(sprintf("  Fetching %s...\n", service_name))

  repeat {
    cat(sprintf("    offset %d\n", offset))
    page <- fetch_page(base_url, bbox, where_clause, offset, max_records)

    if (!is.null(page$features) && nrow(page$features) > 0) {
      pages <- c(pages, list(page$features))
    }

    if (!page$exceeded) break
    offset <- offset + max_records
  }

  if (length(pages) == 0) {
    stop(sprintf("No features returned for service: %s", service_name))
  }

  result <- pages |> dplyr::bind_rows()
  cat(sprintf("  -> %d features fetched\n", nrow(result)))
  result
}

#' Read and prepare one year of NFI shapefile data
#'
#' Reads a national-extent shapefile, filters to woodland, crops to the
#' LEP bounding box in BNG (to avoid transforming all of England), then
#' reprojects to EPSG:4326 to match the API data pipeline.
#'
#' @param year Integer. Survey year.
#' @param shp_path Character. Path to .shp file.
#' @param lep_bbox_27700 bbox object. LEP bounding box in EPSG:27700.
#' @return sf object in EPSG:4326, filtered and cropped.
read_shp_year <- function(year, shp_path, lep_bbox_27700) {
  cat(sprintf("  Reading shapefile for %d...\n", year))

  features <- sf::st_read(shp_path, quiet = TRUE) |>
    dplyr::filter(CATEGORY == "Woodland") |>
    sf::st_crop(lep_bbox_27700) |>
    sf::st_transform(4326)

  cat(sprintf("  -> %d features after filter + crop\n", nrow(features)))
  features
}

# =============================================================================
# Year configuration
# =============================================================================

year_configs <- tibble::tribble(
  ~year, ~service_name,                               ~max_records, ~extra_where,
  2022L, "National_Forest_Inventory_England_2022",    1000L,        NA_character_,
  # NB: service is named "Estate" not "Inventory" for 2023 — FC mislabelling;
  # dataset page title says "National Forest Inventory England 2023" but the
  # underlying ArcGIS service name uses "Estate". Schema is identical.
  2023L, "National_Forest_Estate_England_2023",        2000L,        NA_character_,
  2024L, "National_Forest_Inventory_England_2024",    2000L,        NA_character_
) |>
  dplyr::mutate(
    where_clause = dplyr::if_else(
      is.na(extra_where),
      "CATEGORY='Woodland'",
      sprintf("CATEGORY='Woodland' AND %s", extra_where)
    )
  )

# =============================================================================
# Download raw data for each year
# =============================================================================

dir.create("data/input",   showWarnings = FALSE, recursive = TRUE)
dir.create("data/raw",     showWarnings = FALSE, recursive = TRUE)
dir.create("data/clipped", showWarnings = FALSE, recursive = TRUE)
dir.create("data/output",  showWarnings = FALSE, recursive = TRUE)

# =============================================================================
# Shapefile configuration (historic years not available via API)
# =============================================================================

shp_configs <- tibble::tribble(
  ~year,  ~shp_path,
  2019L, "data/raw/National_Forest_Inventory_England_2019/National_Forest_Inventory_England_2019.shp",
  2020L, "data/raw/National_Forest_Inventory_England_2020/National_Forest_Inventory_England_2020.shp",
  2021L, "data/raw/National_Forest_Inventory_England_2021/National_Forest_Inventory_England_2021.shp"
)

# =============================================================================
# Read and crop historic shapefiles
# =============================================================================

cat("\n--- Reading historic NFI shapefiles ---\n")

shp_data <- purrr::pmap(
  shp_configs,
  \(year, shp_path) {
    read_shp_year(year, shp_path, lep_bbox_27700)
  }
)
names(shp_data) <- as.character(shp_configs$year)

# =============================================================================
# Download raw API data for each year
# =============================================================================

cat("\n--- Downloading NFI data ---\n")

raw_data <- purrr::pmap(
  year_configs |> dplyr::select(year, service_name, where_clause, max_records),
  \(year, service_name, where_clause, max_records) {
    cat(sprintf("\nYear %d:\n", year))
    features <- fetch_nfi_year(service_name, bbox, where_clause, max_records)

    out_path <- sprintf("data/raw/nfi_%d_raw.geojson", year)
    sf::st_write(features, out_path, append = FALSE, quiet = TRUE)
    cat(sprintf("  Saved: %s\n", out_path))

    features
  }
)
names(raw_data) <- year_configs$year

# =============================================================================
# Clip to exact LEP boundary
# =============================================================================

cat("\n--- Clipping to LEP boundary ---\n")

# Combine shapefile and API data into a single named list
all_raw_data <- c(shp_data, raw_data)

# Ensure both are in the same CRS
lep_4326 <- sf::st_transform(lep_boundary, 4326)

clipped_data <- purrr::imap(
  all_raw_data,
  \(features, year) {
    cat(sprintf("  Clipping year %s...\n", year))

    # st_make_valid guards against topology errors in downloaded features
    clipped <- sf::st_make_valid(features) |>
      sf::st_intersection(sf::st_make_valid(lep_4326))

    out_path <- sprintf("data/clipped/nfi_%s_clipped.geojson", year)
    sf::st_write(clipped, out_path, append = FALSE, quiet = TRUE)
    cat(sprintf("  -> %d features | saved: %s\n", nrow(clipped), out_path))

    clipped
  }
)

# =============================================================================
# Calculate forest cover area per year
# =============================================================================

cat("\n--- Calculating area ---\n")

area_results <- purrr::imap(
  clipped_data,
  \(clipped, year) {
    ha <- clipped |>
      sf::st_transform(27700) |>
      sf::st_area() |>
      sum(na.rm = TRUE) |>
      as.numeric() / 10000

    tibble::tibble(Year = as.integer(year), Hectares = round(ha, 1))
  }
) |>
  list_rbind()

# =============================================================================
# Validate
# =============================================================================

cat("\n--- Validation ---\n")

area_results |>
  dplyr::mutate(
    Pct_LEP     = round(Hectares / lep_area_ha * 100, 1),
    YoY_change  = round((Hectares / dplyr::lag(Hectares) - 1) * 100, 2)
  ) |>
  print()

# Flag if outside expected 11–15% range
area_results |>
  dplyr::mutate(pct = Hectares / lep_area_ha * 100) |>
  dplyr::filter(pct < 11 | pct > 15) |>
  (\(x) if (nrow(x) > 0) warning(sprintf(
    "Forest cover outside expected 11-15%% range for year(s): %s",
    paste(x$Year, collapse = ", ")
  )))()

# =============================================================================
# Export
# =============================================================================

area_results <- area_results |> dplyr::arrange(Year)

readr::write_csv(area_results, "data/output/forest_cover_lep.csv")
cat("\nExported: data/output/forest_cover_lep.csv\n")
print(area_results)
