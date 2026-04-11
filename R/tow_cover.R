library(sf)
library(tidyverse)

# =============================================================================
# Constants
# =============================================================================

gdb_path     <- "data/raw/FR_TOW_V1_South_West.gdb"
lep_path     <- "data/input/lep_boundary_4326.geojson"
clipped_path <- "data/clipped/tow_2025_clipped.geojson"
output_path  <- "data/output/tow_cover_lep.csv"

# =============================================================================
# Setup: LEP boundary and bounding box
# =============================================================================

lep_boundary <- sf::st_read(lep_path, quiet = TRUE)

# LEP area in hectares (reproject to BNG for metre-based area calculation)
lep_area_ha <- lep_boundary |>
  sf::st_transform(27700) |>
  sf::st_area() |>
  as.numeric() / 10000

cat(sprintf("LEP area: %.0f ha\n", lep_area_ha))

# LEP boundary in BNG (for efficient cropping in native CRS)
lep_27700 <- sf::st_transform(lep_boundary, 27700)
lep_bbox_27700 <- sf::st_bbox(lep_27700)

# =============================================================================
# Functions
# =============================================================================

#' Read Trees Outside Woodland data from a geodatabase
#'
#' Discovers layers in the geodatabase, reads the feature class,
#' and crops to the LEP bounding box in native CRS for efficiency.
#'
#' @param gdb_path Character. Path to the .gdb directory.
#' @param lep_bbox_27700 bbox object. LEP bounding box in EPSG:27700.
#' @return sf object cropped to the LEP extent, in EPSG:4326.
read_tow_gdb <- function(gdb_path, lep_bbox_27700) {
  layers <- sf::st_layers(gdb_path)
  cat(sprintf("GDB layers found: %s\n", paste(layers$name, collapse = ", ")))

  layer_name <- layers$name[1]
  cat(sprintf("Reading layer: %s\n", layer_name))

  tow <- sf::st_read(gdb_path, layer = layer_name, quiet = TRUE)
  cat(sprintf("  CRS: %s\n", sf::st_crs(tow)$input))
  cat(sprintf("  Features read: %d\n", nrow(tow)))
  cat(sprintf("  Geometry types: %s\n",
              paste(unique(sf::st_geometry_type(tow)), collapse = ", ")))

  # Crop to LEP bbox in native CRS (assumes EPSG:27700)
  source_crs <- sf::st_crs(tow)
  if (source_crs$epsg != 27700) {
    cat("  Warning: source CRS is not EPSG:27700, transforming bbox\n")
    crop_bbox <- sf::st_bbox(sf::st_transform(sf::st_as_sfc(lep_bbox_27700), source_crs))
  } else {
    crop_bbox <- lep_bbox_27700
  }

  tow_cropped <- sf::st_crop(tow, crop_bbox)
  cat(sprintf("  Features after crop: %d\n", nrow(tow_cropped)))

  # Transform to EPSG:4326 to match the pipeline convention
  tow_cropped |> sf::st_transform(4326)
}

#' Clip TOW features to the exact LEP boundary
#'
#' Performs precise intersection with the LEP polygon and saves the
#' clipped result to GeoJSON. Filters to polygon geometries only
#' to discard intersection slivers (lines, points).
#'
#' @param tow_features sf object. TOW data in EPSG:4326.
#' @param lep_boundary sf object. LEP boundary polygon in EPSG:4326.
#' @param output_path Character. Path to save clipped GeoJSON.
#' @return sf object clipped to the LEP boundary.
clip_tow_to_lep <- function(tow_features, lep_boundary, output_path) {
  cat("Clipping TOW to LEP boundary...\n")

  clipped <- sf::st_make_valid(tow_features) |>
    sf::st_intersection(sf::st_make_valid(lep_boundary)) |>
    sf::st_collection_extract("POLYGON")

  cat(sprintf("  Features after clip: %d\n", nrow(clipped)))

  sf::st_write(clipped, output_path, append = FALSE, quiet = TRUE)
  cat(sprintf("  Saved: %s\n", output_path))

  clipped
}

#' Calculate total TOW area in hectares
#'
#' Reprojects to EPSG:27700 (British National Grid) for accurate
#' metre-based area calculation.
#'
#' @param clipped sf object. Clipped TOW features.
#' @return Numeric. Total area in hectares.
calculate_tow_area <- function(clipped) {
  clipped |>
    sf::st_transform(27700) |>
    sf::st_area() |>
    sum(na.rm = TRUE) |>
    as.numeric() / 10000
}

# =============================================================================
# Execute
# =============================================================================

cat("\n--- Reading TOW geodatabase ---\n")
tow_features <- read_tow_gdb(gdb_path, lep_bbox_27700)

cat("\n--- Clipping to LEP boundary ---\n")
tow_clipped <- clip_tow_to_lep(tow_features, lep_boundary, clipped_path)

cat("\n--- Calculating area ---\n")
tow_ha <- calculate_tow_area(tow_clipped)
cat(sprintf("TOW area: %.1f ha\n", tow_ha))

# =============================================================================
# Validate
# =============================================================================

cat("\n--- Validation ---\n")

tow_pct <- tow_ha / lep_area_ha * 100
cat(sprintf("TOW as %% of LEP area: %.1f%%\n", tow_pct))
cat(sprintf("Feature count: %d\n", nrow(tow_clipped)))
cat(sprintf("Geometry types: %s\n",
            paste(unique(sf::st_geometry_type(tow_clipped)), collapse = ", ")))

# Context: NFI woodland cover is ~10,600 ha
nfi_path <- "data/output/forest_cover_lep.csv"
if (file.exists(nfi_path)) {
  nfi_latest <- readr::read_csv(nfi_path, show_col_types = FALSE) |>
    dplyr::slice_max(Year, n = 1)
  cat(sprintf("NFI woodland (latest, %d): %.1f ha (%.1f%% of LEP)\n",
              nfi_latest$Year, nfi_latest$Hectares,
              nfi_latest$Hectares / lep_area_ha * 100))
  combined <- tow_ha + nfi_latest$Hectares
  cat(sprintf("Combined (NFI + TOW): %.1f ha (%.1f%% of LEP)\n",
              combined, combined / lep_area_ha * 100))
}

if (tow_pct < 1 || tow_pct > 20) {
  warning(sprintf("TOW cover %.1f%% is outside expected 1-20%% range", tow_pct))
}

# =============================================================================
# Export
# =============================================================================

result <- tibble::tibble(Year = 2025L, Hectares = round(tow_ha, 1))

readr::write_csv(result, output_path)
cat(sprintf("\nExported: %s\n", output_path))
print(result)
