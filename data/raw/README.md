# Raw data

These files are extracts of public datasets, saved as plain CSV. They were
downloaded in December 2026 and are never modified by the code;
`R/01_clean_data.R` reads them and writes cleaned versions to
`data/processed/`.

## `cec/cec_new_zev_sales_zip_quarter.csv`

New zero-emission vehicle sales by ZIP code and quarter, 2008–2026.

- **Source:** California Energy Commission (CEC), *New ZEV Sales in
  California*, file `New_ZEV_Sales_Last_updated_10-13-2026_ada.xlsx` (data as
  of September 30, 2026), <https://www.energy.ca.gov/files/zev-and-infrastructure-stats-data>.
- **Extract:** the `ZIP` worksheet, all 145,309 rows, unchanged.
- **Notes:** the CEC counts a new sale when a vehicle appears in the DMV
  registration database with no previous owner and a low odometer reading. It
  revised this definition for 2021 onward and again for 2023 onward. Before
  2018 the DMV sent the CEC snapshots only twice a year. ZIP `99999` means
  unknown.

| Variable | Description |
|---|---|
| `data_year` | Calendar year of sale |
| `quarter` | Quarter of sale (1–4) |
| `zip` | ZIP code of the registered owner |
| `fuel_type` | `Electric` (BEV), `PHEV` or `Hydrogen` (fuel cell) |
| `n_vehicles` | Number of new vehicles sold |

## `cec/cec_vehicle_population_zip_year.csv`

Registered light-duty vehicles by ZIP code, year and fuel type, 2012–2024.

- **Source:** CEC, *Light-Duty Vehicle Population in California*, file
  `Vehicle_Population_Last_updated_04-28-2026_ada.xlsx` (data as of
  December 31, 2025); same download page as above.
- **Extract:** the `ZIP` worksheet, years 2012–2024, summed by year, ZIP code
  and fuel group, with one column per fuel group.

| Variable | Description |
|---|---|
| `data_year` | Year of the registration count |
| `zip` | ZIP code |
| `gasoline`, `diesel`, `gasoline_hybrid` | Registered conventional and hybrid vehicles |
| `battery_electric_bev`, `plug_in_hybrid_phev`, `fuel_cell_fcev` | Registered zero-emission vehicles |
| `other` | Other fuel types |

The analysis uses the total of all columns (the fleet, the denominator of the
outcome) and the hybrid share (a control), both from the year before sale.

## `openei/openei_ca_zip_utility_rates_2013_2023.csv`

Electric utilities serving each California ZIP code and their average
residential rates, 2013–2023.

- **Source:** National Renewable Energy Laboratory (NREL), *U.S. Electric
  Utility Companies and Rates: Look-up by Zipcode*, one release per year,
  compiled from EIA Form 861. Files are at
  `https://data.openei.org/files/<submission id>/<file name>`, with submission
  ids 444 (2013), 445 (2014), 446 (2015), 447 (2016), 448 (2017), 449 (2018),
  4042 (2019), 5650 (2020), 5806 (2021), 5993 (2022) and 6225 (2023). Each
  year has one file for investor-owned utilities (`iouzipcodes<year>.csv`, or
  `iou_zipcodes_<year>.csv` from 2019; `iouzipcodes2014_2.csv` for 2014) and
  one for all other utilities (`noniou...`).
- **Extract:** rows with `state == "CA"`.

| Variable | Description |
|---|---|
| `year` | Release year |
| `file_type` | `IOU` (investor-owned utility) or `nonIOU` |
| `zip` | ZIP code |
| `eiaid` | EIA utility identifier |
| `service_type` | `Bundled` (energy and delivery), `Delivery` or `Energy`. The analysis uses `Bundled` |
| `res_rate` | Utility's average residential rate in $/kWh (revenue divided by kWh sold); the same for all of a utility's ZIP codes in a year |

## `openei/openei_ca_utilities.csv`

Names and ownership of the 47 California utilities in the file above.

| Variable | Description |
|---|---|
| `eiaid` | EIA utility identifier |
| `utility_name` | Utility name |
| `ownership` | `Investor Owned`, `Municipal`, `Cooperative`, `Political Subdivision` or `Federal` |

## `eia/eia_retail_regular_gasoline_monthly.csv`

Monthly retail price of regular gasoline, 2010–2025.

- **Source:** U.S. Energy Information Administration,
  <https://www.eia.gov/dnav/pet/pet_pri_gnd_dcus_sca_m.htm>. Series
  `EMM_EPMR_PTE_SCA_DPG` (California), `EMM_EPMR_PTE_Y05LA_DPG` (Los Angeles),
  `EMM_EPMR_PTE_Y05SF_DPG` (San Francisco) and `EMM_EPMR_PTE_NUS_DPG` (U.S.).

| Variable | Description |
|---|---|
| `region` | `CA`, `LA`, `SF` or `US` |
| `eia_series_id` | EIA series identifier |
| `year`, `month` | Month of the price |
| `price_usd_per_gal` | Average retail price, all formulations, $/gallon |

## `census/census_2020_zcta_county_relationship_ca.csv`

Links each ZIP code tabulation area (ZCTA) to the county or counties it
overlaps; 1,996 rows.

- **Source:** U.S. Census Bureau, 2020 ZCTA to County relationship file,
  `tab20_zcta520_county20_natl.txt`,
  <https://www2.census.gov/geo/docs/maps-data/data/rel2020/zcta520/>.
- **Extract:** rows whose county identifier starts with `06` (California).

| Variable | Description |
|---|---|
| `GEOID_ZCTA5_20` | ZCTA (ZIP code) |
| `AREALAND_ZCTA5_20` | Land area of the ZCTA, m² |
| `GEOID_COUNTY_20` | County FIPS code |
| `NAMELSAD_COUNTY_20` | County name |
| `AREALAND_PART` | Land area of the ZCTA–county overlap, m² |

Each ZIP code is assigned to the county containing most of its land area.
