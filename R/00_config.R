# =============================================================================
# 00_config.R
# Project-wide settings: packages, paths, sample window and constants.
# Every other script sources this file first, so a change here propagates.
# =============================================================================

suppressPackageStartupMessages({
  library(data.table)
  library(estimatr)
  library(ggplot2)
  library(sandwich)
  library(lmtest)
})

# ---- Paths (relative to the repository root; run scripts from there) -------
PATHS <- list(
  raw_cec    = file.path("data", "raw", "cec"),
  raw_openei = file.path("data", "raw", "openei"),
  raw_eia    = file.path("data", "raw", "eia"),
  raw_census = file.path("data", "raw", "census"),
  processed  = file.path("data", "processed"),
  tables     = file.path("output", "tables"),
  figures    = file.path("output", "figures"),
  logs       = file.path("output", "logs")
)
invisible(lapply(PATHS[c("processed", "tables", "figures", "logs")],
                 dir.create, showWarnings = FALSE, recursive = TRUE))

# ---- Sample window -----------------------------------------------------------
# Main sample: 2014Q1-2022Q4. It starts with the first year of Bushnell,
# Muehlegger & Rapson (2022) and ends before the CEC changed how it counts a
# "new" sale in 2023.
YEAR_START <- 2014L
YEAR_END   <- 2022L

# ---- Gasoline price regions --------------------------------------------------
# EIA publishes retail gasoline prices for California, Los Angeles and San
# Francisco. Counties in the LA and SF Bay Area metro regions get the metro
# series; every other county gets the statewide series.
LA_COUNTIES <- c("Los Angeles", "Orange", "Riverside", "San Bernardino",
                 "Ventura")
SF_COUNTIES <- c("Alameda", "Contra Costa", "Marin", "Napa", "San Francisco",
                 "San Mateo", "Santa Clara", "Solano", "Sonoma")

# ---- Fuel-economy constants for cost-per-mile conversions --------------------
# Same assumptions as Bushnell et al.: a 30 mpg gasoline car and a 4 mi/kWh BEV.
ICE_MPG    <- 30
BEV_MI_KWH <- 4

# ---- Reproducibility ---------------------------------------------------------
SEED <- 5200L
set.seed(SEED)
