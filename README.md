# Do energy prices drive electric vehicle adoption in California?

STAT 5200 final project of Jiaxin Liu, Fall 2026. The project
revisits the question studied in

> Bushnell, J. B., Muehlegger, E., and Rapson, D. S. (2022). "Energy prices and
> electric vehicle adoption." NBER Working Paper 29842; forthcoming in
> *Journal of Political Economy Microeconomics*.

and asks whether **higher gasoline prices encourage**, and **higher electricity
prices discourage**, purchases of battery electric vehicles (BEVs) in
California. The paper uses DMV registrations and station-level gasoline prices for census
block groups in 2014–2017, while this project uses a dataset of 1,360 ZIP
codes over 2014–2022 (48,960 ZIP-quarters, 96.5% of the state's new BEV
sales). The longer window adds the 2022 gasoline price spike and the sharp
divergence of utility electricity rates after 2019. Because public gasoline
prices barely differ across regions, the project also shows explicitly how
much price variation each model leaves for identification, compares ZIP codes
in the same county served by different utilities, and tests whether rural and
urban ZIP codes respond differently.

**Main findings**

- **Electricity prices:** small negative effect, never statistically different
  from zero in any fixed-effects design, even though utility rates rose by very
  different amounts (for example +19 cents/kWh at SDG&E, +4 cents/kWh at SMUD).
- **Gasoline prices:** positive effect when year-to-year variation is used
  (elasticity about 0.3–1.0). The estimate is not robust when only within-year
  variation is used, because gasoline prices move almost in lockstep across
  the state and the COVID-19 quarter dominates that variation.
- **Rural ZIP codes** respond *less* to gasoline prices than other ZIP codes.

## How to run

Requirements: R (4.3 or later) with the packages `data.table`, `estimatr`,
`ggplot2`, `sandwich` and `lmtest`. No internet access is needed: the raw data
are included in `data/raw/`.

```r
install.packages(c("data.table", "estimatr", "ggplot2", "sandwich", "lmtest"))
```

From the repository root:

```sh
Rscript run_all.R
```

This runs every script in order, each in a fresh R session, saves its console
output to `output/logs/`, and rewrites everything in `output/`. It takes about
ten seconds on a laptop. Each script can also be run by itself from the
repository root once the scripts before it have run, for example
`Rscript R/04_models.R`. All paths are relative to the repository root, so
scripts must be run from there.

## What is in the repository

| Path | Purpose | Report output |
|---|---|---|
| `run_all.R` | Runs the whole project, logs each script and records `sessionInfo()` | |
| `R/00_config.R` | Packages, paths, the sample window (2014–2022), the counties assigned to the Los Angeles and San Francisco gasoline price series, the fuel-economy constants (30 mpg, 4 mi/kWh) and the seed. Sourced by every other script | |
| `R/utils.R` | Shared helper functions: data checks, the implied relative valuation γ with its delta-method standard error, fixed-effect demeaning, and the LaTeX table writer. Sourced by every other script | |
| `R/01_clean_data.R` | Cleans each raw source into one tidy file in `data/processed/`: EV sales by ZIP and quarter, the registered fleet by ZIP and year, electricity prices by utility and by ZIP, the ZIP-to-county map with gasoline region, and quarterly gasoline prices | |
| `R/02_build_panel.R` | Applies the sample rules and builds the balanced ZIP × quarter panel (and a ZIP × year version); logs the sample facts quoted in the report | numbers in Section 2 |
| `R/03_descriptives.R` | Summary statistics, prices of the largest utilities, price variation left after fixed effects, and the three figures | Tables 2–4, Figures 1–3, numbers in Section 2 |
| `R/04_models.R` | Main BEV regressions, PHEV regressions, robustness checks, heterogeneity by vehicle density, the implied γ; writes `key_numbers.csv` | Tables 5–8, numbers in Section 4 |
| `data/raw/` | Public raw data extracts, never modified; see `data/raw/README.md` for sources and variables | |
| `data/processed/` | Created by scripts 01–02; not stored in the repository | |
| `output/tables/` | LaTeX table fragments for the report, plus `key_numbers.csv` and `key_numbers_heterogeneity.csv` with every coefficient, standard error, elasticity and γ | |
| `output/figures/` | PDF figures, one per figure in the report | |
| `output/logs/` | Console output of each script and the R session information. Every number in the text of the report is taken from these logs, the tables or `key_numbers.csv` | |

| Report item | File | Script |
|---|---|---|
| Table 1: data sources | written in the report; details in `data/raw/README.md` | |
| Table 2: summary statistics | `output/tables/tab_summary_stats.tex` | `03` |
| Table 3: electricity prices of the largest utilities | `output/tables/tab_utility_rates.tex` | `03` |
| Table 4: price variation left after fixed effects | `output/tables/tab_variation.tex` | `03` |
| Table 5: energy prices and new BEV sales (main results) | `output/tables/tab_main_bev.tex` | `04` |
| Table 6: energy prices and new PHEV sales | `output/tables/tab_phev.tex` | `04` |
| Table 7: robustness of the baseline specification | `output/tables/tab_robustness.tex` | `04` |
| Table 8: price responses by vehicle density | `output/tables/tab_heterogeneity.tex` | `04` |
| Figure 1: new EV sales per 1,000 registered vehicles | `output/figures/fig_ev_sales.pdf` | `03` |
| Figure 2: electricity prices of the five largest utilities | `output/figures/fig_elec_prices.pdf` | `03` |
| Figure 3: gasoline prices by EIA region | `output/figures/fig_gas_prices.pdf` | `03` |

## Data

All inputs are public and are included in `data/raw/` as plain CSV extracts, so
the project runs without downloading anything. `data/raw/README.md` gives, for
each file, the exact source, where to download it, how the extract was made,
and the variables it contains.

| Variable | Source | Level |
|---|---|---|
| New BEV and PHEV sales | California Energy Commission, *New ZEV Sales* (built from DMV registration records) | ZIP × quarter |
| Registered vehicles | California Energy Commission, *Light-Duty Vehicle Population* | ZIP × year |
| Electricity price | NREL / OpenEI, *U.S. Electric Utility Companies and Rates: Look-up by Zipcode* (from EIA Form 861) | utility × year |
| Gasoline price | U.S. EIA retail regular gasoline (California, Los Angeles, San Francisco) | region × month |
| ZIP to county | U.S. Census Bureau, 2020 ZCTA–county relationship file | ZIP |

The sample ends in 2022 because the CEC changed its definition of a new sale
in 2023. ZIP codes are kept if they match a county and a utility, appear in the
fleet data every year from 2013 to 2022, and had at least 1,000 registered
vehicles in 2013.

## Coding conventions

- **One command reproduces everything.** No number in the report is typed by
  hand from an interactive session: tables and figures are written by the
  scripts, and every number quoted in the text is in `key_numbers.csv` or in
  the logs.
- **Relative paths only**, always from the repository root. All paths and
  constants are defined once, in `R/00_config.R`.
- **Raw data are never modified.** Every derived file is written by code to
  `data/processed/` or `output/`.
- **Shared code lives in one place.** Functions used by more than one script
  are in `R/utils.R` and are documented where they are defined.
- **Scripts are numbered in run order** and each begins with a header stating
  its purpose, inputs and outputs.
- **Checks are in the code.** `assert_that()` stops the pipeline if a raw file
  has unexpected columns, a utility has two rates in one year, a ZIP code
  appears twice in the county map, a gasoline quarter is incomplete, a key
  variable is missing, or the panel is not balanced.
- **Randomness is seeded** (`SEED` in `R/00_config.R`), although no step of
  the current analysis draws random numbers.
- **Figures do not rely on colour alone.** Every line is labelled directly at
  its end, and the palette was checked for colour-blind safety.
- **Consistent style:** snake_case names and lines of at most 90 characters.

## Methods implemented

- `fit_spec()` (`R/04_models.R`): OLS with the fixed effects absorbed by
  `estimatr::lm_robust()` and standard errors clustered by county (Stata-type
  small-sample correction). For each model it also returns the implied γ, a
  Wald test of γ = 1, and the elasticities at the sample means.
- `implied_gamma()` (`R/utils.R`): the weight consumers put on electricity
  costs relative to gasoline costs per mile, γ = −4β<sub>e</sub> / (0.30β<sub>g</sub>),
  as in Bushnell et al., with a delta-method standard error.
- `demean_fe()` (`R/utils.R`): removes several sets of fixed effects by
  alternating projections. Used to measure how much price variation each
  design leaves for identification (Table 4).
- `winsorize()` (`R/04_models.R`): caps the outcome at its 99.9th percentile,
  to limit the influence of rental and corporate fleet registrations.
- County Poisson model (`R/04_models.R`): quasi-Poisson regression of
  county-quarter BEV counts with the registered fleet as exposure and
  county-clustered standard errors from `sandwich::vcovCL()`.
- `write_reg_table()`, `tidy_fit()` (`R/utils.R`): write the regression tables
  as LaTeX `booktabs` fragments.

## Use of AI tools

I used Claude (Anthropic) to help write and check the R code, and to improve the
report writing.
