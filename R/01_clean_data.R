# =============================================================================
# 01_clean_data.R
# Reads each raw source, applies source-specific cleaning, and writes one tidy
# file per source to data/processed/. Raw files are never modified.
#
# Inputs  (data/raw/):
#   cec/cec_new_zev_sales_zip_quarter.csv        CEC new ZEV sales (DMV-based)
#   cec/cec_vehicle_population_zip_year.csv      CEC light-duty vehicle stock
#   openei/openei_ca_zip_utility_rates_*.csv     NREL/OpenEI ZIP-utility rates
#   openei/openei_ca_utilities.csv               utility names and ownership
#   eia/eia_retail_regular_gasoline_monthly.csv  EIA retail gasoline prices
#   census/census_2020_zcta_county_relationship_ca.csv  ZCTA-county crosswalk
# Outputs (data/processed/):
#   ev_sales_zip_quarter.csv, fleet_zip_year.csv, elec_price_zip_year.csv,
#   zip_utility_map.csv, gas_price_region_quarter.csv, zip_county.csv
# =============================================================================

source(file.path("R", "00_config.R"))
source(file.path("R", "utils.R"))

# ---- 1. New EV sales by ZIP x quarter ---------------------------------------
sales_raw <- fread(file.path(PATHS$raw_cec, "cec_new_zev_sales_zip_quarter.csv"),
                   colClasses = list(character = "zip"))
assert_that(all(c("data_year", "quarter", "zip", "fuel_type", "n_vehicles") %in%
                  names(sales_raw)), "unexpected CEC sales columns")

sales <- sales_raw[is_ca_zip(zip) & fuel_type %in% c("Electric", "PHEV")]
sales[, fuel := fifelse(fuel_type == "Electric", "bev", "phev")]
sales <- dcast(sales, zip + data_year + quarter ~ fuel,
               value.var = "n_vehicles", fun.aggregate = sum, fill = 0)
setnames(sales, "data_year", "year")
assert_that(sales[, all(bev >= 0 & phev >= 0)], "negative sales counts")
fwrite(sales, file.path(PATHS$processed, "ev_sales_zip_quarter.csv"))

# ---- 2. Light-duty vehicle stock by ZIP x year --------------------------------
fleet <- fread(file.path(PATHS$raw_cec, "cec_vehicle_population_zip_year.csv"),
               colClasses = list(character = "zip"))
fuel_cols <- setdiff(names(fleet), c("data_year", "zip"))
fleet[, fleet_total := rowSums(.SD), .SDcols = fuel_cols]
fleet <- fleet[is_ca_zip(zip), .(
  zip, year = data_year, fleet_total,
  fleet_hybrid = gasoline_hybrid,
  fleet_ev     = battery_electric_bev + plug_in_hybrid_phev
)]
fwrite(fleet, file.path(PATHS$processed, "fleet_zip_year.csv"))

# ---- 3. Residential electricity prices ---------------------------------------
# OpenEI reports one average residential rate per utility and year (revenue /
# sales from EIA-861) and lists the utilities serving each ZIP code.
rates_raw <- fread(file.path(PATHS$raw_openei,
                             "openei_ca_zip_utility_rates_2013_2023.csv"),
                   colClasses = list(character = "zip"))
utilities <- fread(file.path(PATHS$raw_openei, "openei_ca_utilities.csv"))
bundled <- rates_raw[service_type == "Bundled" & res_rate > 0]

# 3a. Utility x year rate (identical across a utility's ZIP rows).
util_rate <- unique(bundled[, .(eiaid, year, res_rate)])
assert_that(!anyDuplicated(util_rate[, .(eiaid, year)]),
            "a utility has more than one residential rate in a year")
util_rate[, p_elec := 100 * res_rate]          # cents per kWh
util_rate <- merge(util_rate[, .(eiaid, year, p_elec)], utilities, by = "eiaid")
fwrite(util_rate, file.path(PATHS$processed, "elec_price_utility_year.csv"))

# 3b. Fixed ZIP -> utility map. NREL revised the mapping in some years; using
#     one mid-sample map (2018) keeps price changes from reflecting map changes.
zip_util <- unique(bundled[year == 2018L & is_ca_zip(zip), .(zip, eiaid)])
zip_util[, n_utilities := .N, by = zip]
fwrite(zip_util, file.path(PATHS$processed, "zip_utility_map.csv"))

# 3c. ZIP x year price = simple mean over the utilities serving the ZIP.
#     (No customer counts by ZIP exist publicly, so utilities get equal weight;
#     the robustness checks restrict to single-utility ZIPs.)
elec_zip <- merge(zip_util, util_rate[, .(eiaid, year, p_elec)],
                  by = "eiaid", allow.cartesian = TRUE)
elec_zip <- elec_zip[, .(p_elec = mean(p_elec), n_utilities = first(n_utilities),
                         main_eiaid = eiaid[1]), by = .(zip, year)]
fwrite(elec_zip, file.path(PATHS$processed, "elec_price_zip_year.csv"))

# ---- 4. ZIP -> county (largest land-area share) ------------------------------
rel <- fread(file.path(PATHS$raw_census,
                       "census_2020_zcta_county_relationship_ca.csv"),
             colClasses = list(character = c("GEOID_ZCTA5_20", "GEOID_COUNTY_20")))
rel[, county := sub(" County$", "", NAMELSAD_COUNTY_20)]
zip_county <- rel[order(-AREALAND_PART), .SD[1], by = GEOID_ZCTA5_20][
  , .(zip = GEOID_ZCTA5_20, county_fips = GEOID_COUNTY_20, county,
      land_sqkm = AREALAND_ZCTA5_20 / 1e6)]
zip_county[, gas_region := fifelse(county %in% LA_COUNTIES, "LA",
                           fifelse(county %in% SF_COUNTIES, "SF", "CA"))]
assert_that(!anyDuplicated(zip_county$zip), "duplicate ZIPs in county map")
fwrite(zip_county, file.path(PATHS$processed, "zip_county.csv"))

# ---- 5. Gasoline prices: region x quarter ------------------------------------
gas <- fread(file.path(PATHS$raw_eia, "eia_retail_regular_gasoline_monthly.csv"))
gas[, quarter := (month - 1L) %/% 3L + 1L]
gas_q <- gas[, .(p_gas = 100 * mean(price_usd_per_gal), n_months = .N),
             by = .(gas_region = region, year, quarter)]
assert_that(gas_q[year %between% c(YEAR_START - 1L, YEAR_END), all(n_months == 3)],
            "incomplete gasoline quarters in the sample window")
fwrite(gas_q[, !"n_months"], file.path(PATHS$processed,
                                       "gas_price_region_quarter.csv"))

message("01_clean_data.R: done")
