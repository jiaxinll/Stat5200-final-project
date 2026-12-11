# =============================================================================
# 02_build_panel.R
# Merges the cleaned sources into the analysis panels:
#   panel_zip_quarter.csv  ZIP x quarter, 2014Q1-2022Q4 (main sample)
#   panel_zip_year.csv     ZIP x year, same ZIPs (robustness)
#
# Sample rules:
#   * California ZIPs with a county, an electricity provider, and a fleet
#     record in every year from YEAR_START - 1 to YEAR_END.
#   * At least 1,000 registered light-duty vehicles in the year before the
#     sample starts, so that per-vehicle rates are not driven by tiny ZIPs
#     (e.g., PO-box ZIPs).
# =============================================================================

source(file.path("R", "00_config.R"))
source(file.path("R", "utils.R"))

read_proc <- function(f) {
  fread(file.path(PATHS$processed, f), colClasses = list(character = "zip"))
}
sales      <- read_proc("ev_sales_zip_quarter.csv")
fleet      <- read_proc("fleet_zip_year.csv")
elec       <- read_proc("elec_price_zip_year.csv")
zip_county <- read_proc("zip_county.csv")
gas        <- fread(file.path(PATHS$processed, "gas_price_region_quarter.csv"))

MIN_FLEET <- 1000L
years_needed <- (YEAR_START - 1L):YEAR_END

# ---- 1. ZIP universe ---------------------------------------------------------
fleet_ok <- fleet[year %in% years_needed, .(n_years = .N,
                  base_fleet = fleet_total[year == YEAR_START - 1L]), by = zip]
fleet_ok <- fleet_ok[n_years == length(years_needed) & base_fleet >= MIN_FLEET]
elec_ok  <- elec[year %in% YEAR_START:YEAR_END, .N, by = zip][
  N == length(YEAR_START:YEAR_END)]
zips <- Reduce(intersect, list(fleet_ok$zip, elec_ok$zip, zip_county$zip))
message(sprintf("ZIP universe: %d ZIPs", length(zips)))

# ---- 2. Balanced ZIP x quarter skeleton --------------------------------------
panel <- CJ(zip = zips, year = YEAR_START:YEAR_END, quarter = 1:4)

# EV sales: ZIP-quarters with no recorded sale are true zeros.
panel <- merge(panel, sales, by = c("zip", "year", "quarter"), all.x = TRUE)
panel[is.na(bev), bev := 0]
panel[is.na(phev), phev := 0]

# Fleet: use the stock at the end of the previous year (predetermined).
fleet_lag <- fleet[, .(zip, year = year + 1L, fleet_lag = fleet_total,
                       hybrid_share_lag = 100 * fleet_hybrid / fleet_total,
                       ev_share_lag = 100 * fleet_ev / fleet_total)]
panel <- merge(panel, fleet_lag, by = c("zip", "year"), all.x = TRUE)

# Geography and gasoline region.
panel <- merge(panel, zip_county, by = "zip", all.x = TRUE)

# Electricity price (annual, by utility).
panel <- merge(panel, elec[, .(zip, year, p_elec, n_utilities, main_eiaid)],
               by = c("zip", "year"), all.x = TRUE)

# Gasoline price: current quarter and previous quarter.
gas[, yq_index := year * 4L + quarter]
gas_lag <- gas[, .(gas_region, yq_index = yq_index + 1L, p_gas_lag = p_gas)]
panel[, yq_index := year * 4L + quarter]
panel <- merge(panel, gas[, .(gas_region, yq_index, p_gas)],
               by = c("gas_region", "yq_index"), all.x = TRUE)
panel <- merge(panel, gas_lag, by = c("gas_region", "yq_index"), all.x = TRUE)

# ---- 3. Derived variables -----------------------------------------------------
panel[, `:=`(
  bev_per_1k   = 1000 * bev / fleet_lag,     # new BEVs per 1,000 registered cars
  phev_per_1k  = 1000 * phev / fleet_lag,
  log_fleet    = log(fleet_lag),
  cpm_gas      = p_gas / ICE_MPG,            # cents per mile, gasoline car
  cpm_elec     = p_elec / BEV_MI_KWH,        # cents per mile, BEV
  yq           = sprintf("%dQ%d", year, quarter),
  single_util  = n_utilities == 1L
)]
panel[, cpm_saving := cpm_gas - cpm_elec]   # BEV operating-cost advantage

# Vehicle density before the sample (registered vehicles per km^2 of land),
# split into terciles; used for the heterogeneity analysis.
base <- fleet[year == YEAR_START - 1L, .(zip, base_fleet = fleet_total)]
panel <- merge(panel, base, by = "zip", all.x = TRUE)
panel[, log_density := log(base_fleet / land_sqkm)]
dens_cut <- quantile(unique(panel[, .(zip, log_density)])$log_density,
                     c(0, 1 / 3, 2 / 3, 1))
panel[, density_tercile := cut(log_density, dens_cut, include.lowest = TRUE,
                               labels = c("low", "mid", "high"))]

assert_that(!anyNA(panel[, .(bev_per_1k, p_gas, p_gas_lag, p_elec, county)]),
            "missing values in key panel variables")
assert_that(nrow(panel) == length(zips) * length(YEAR_START:YEAR_END) * 4,
            "panel is not balanced")
setorder(panel, zip, year, quarter)
panel[, yq_index := NULL]
fwrite(panel, file.path(PATHS$processed, "panel_zip_quarter.csv"))

# ---- 4. Annual panel (robustness) --------------------------------------------
annual <- panel[, .(bev = sum(bev), phev = sum(phev),
                    p_gas = mean(p_gas), p_elec = first(p_elec),
                    fleet_lag = first(fleet_lag),
                    hybrid_share_lag = first(hybrid_share_lag),
                    county = first(county), gas_region = first(gas_region),
                    single_util = first(single_util),
                    main_eiaid = first(main_eiaid),
                    density_tercile = first(density_tercile)),
                by = .(zip, year)]
annual[, `:=`(bev_per_1k = 1000 * bev / fleet_lag,
              phev_per_1k = 1000 * phev / fleet_lag,
              log_fleet = log(fleet_lag))]
fwrite(annual, file.path(PATHS$processed, "panel_zip_year.csv"))

message(sprintf("02_build_panel.R: %s ZIP-quarters, %s ZIP-years",
                format(nrow(panel), big.mark = ","),
                format(nrow(annual), big.mark = ",")))

# ---- 5. Sample facts quoted in the report (Section 2) -------------------------
zip_util <- fread(file.path(PATHS$processed, "zip_utility_map.csv"),
                  colClasses = list(character = "zip"))
sales_all <- fread(file.path(PATHS$raw_cec, "cec_new_zev_sales_zip_quarter.csv"),
                   colClasses = list(character = "zip"))
bev_state <- sales_all[fuel_type == "Electric" &
                         data_year %between% c(YEAR_START, YEAR_END), sum(n_vehicles)]
zips_df <- unique(panel[, .(zip, single_util)])
cat("\n== Sample facts quoted in the report ==\n")
cat(sprintf("ZIP codes: %d | quarters: %d | observations: %s\n",
            uniqueN(panel$zip), uniqueN(panel$yq), format(nrow(panel), big.mark = ",")))
cat(sprintf("Counties: %d | utilities serving sample ZIPs: %d\n",
            uniqueN(panel$county), uniqueN(zip_util[zip %in% panel$zip, eiaid])))
cat(sprintf("ZIP codes served by more than one utility: %.1f%%\n",
            100 * mean(!zips_df$single_util)))
cat(sprintf("Share of statewide new BEV sales %d-%d in the sample: %.1f%% (%s of %s)\n",
            YEAR_START, YEAR_END, 100 * sum(panel$bev) / bev_state,
            format(sum(panel$bev), big.mark = ","), format(bev_state, big.mark = ",")))
