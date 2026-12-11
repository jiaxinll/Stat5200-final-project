# =============================================================================
# 04_models.R
# Estimates the effect of gasoline and electricity prices on new EV sales.
#
# Outcome  y_zt : new BEVs (or PHEVs) per 1,000 registered light-duty vehicles
#                 in ZIP z and quarter t (winsorized at the 99.9th percentile).
# Regressors    : gasoline price ($/gal; EIA region x quarter) and average
#                 residential electricity price (cents/kWh; utility x year).
# Inference     : standard errors clustered by county.
#
# Outputs (output/tables/):
#   tab_main_bev.tex     main specifications for BEVs
#   tab_phev.tex         same designs for plug-in hybrids
#   tab_robustness.tex   robustness checks around the baseline (column 4)
#   tab_heterogeneity.tex  price responses by vehicle density
#   key_numbers.csv      every number quoted in the report text
# =============================================================================

source(file.path("R", "00_config.R"))
source(file.path("R", "utils.R"))

panel <- fread(file.path(PATHS$processed, "panel_zip_quarter.csv"),
               colClasses = list(character = "zip"))

# ---- Variable preparation ----------------------------------------------------
WINSOR_P <- 0.999
winsorize <- function(x, p = WINSOR_P) pmin(x, quantile(x, p))
panel[, `:=`(
  bev_w       = winsorize(bev_per_1k),
  phev_w      = winsorize(phev_per_1k),
  log_bev     = log1p(bev_per_1k),
  gas         = p_gas / 100,               # $/gal
  gas_lag     = p_gas_lag / 100,
  elec        = p_elec,                    # cents/kWh
  covid       = as.integer(yq == "2020Q2"),# lockdown quarter
  t           = year + (quarter - 1) / 4,  # continuous time for trends
  county_year = paste(county, year),
  dens_year   = paste(density_tercile, year),
  low_dens    = as.integer(density_tercile == "low"),
  high_dens   = as.integer(density_tercile == "high")
)]

# A 1 cent/mile change in gasoline cost = ICE_MPG cents/gal = ICE_MPG/100 $/gal.
GAS_MPG_SCALE <- ICE_MPG / 100
CONTROLS <- c("hybrid_share_lag", "log_fleet")

# ---- Estimation helper -------------------------------------------------------

#' Fit one specification with clustered SEs and collect table inputs.
#'
#' @param data    data.table.
#' @param y       outcome name.
#' @param rhs     character vector of regressors (first two: gas, elec).
#' @param fe      one-sided formula of fixed effects, or NULL.
#' @param flags   named list of strings for the specification rows.
#' @param cluster clustering variable name.
#' @param gas_var name of the gasoline regressor (for gamma).
#' @return list(coef, se, p, vcov, stats, gamma, p_gamma1, elasticity, fit)
fit_spec <- function(data, y, rhs, fe = NULL, flags = list(),
                     cluster = "county", gas_var = "gas") {
  f <- as.formula(paste(y, "~", paste(rhs, collapse = " + ")))
  fit <- if (is.null(fe)) {
    lm_robust(f, data = data, clusters = data[[cluster]], se_type = "stata")
  } else {
    lm_robust(f, data = data, fixed_effects = !!fe,
              clusters = data[[cluster]], se_type = "stata")
  }
  out <- tidy_fit(fit, stats = flags)
  b <- coef(fit); V <- vcov(fit)
  ybar <- mean(data[[y]])
  out$fit <- fit
  if (all(c(gas_var, "elec") %in% names(b))) {
    g <- implied_gamma(b, V, gas = gas_var, elec = "elec", mpg = GAS_MPG_SCALE)
    # Wald test of gamma = 1  <=>  BEV_MI_KWH * b_elec + scale * b_gas = 0
    w <- setNames(c(GAS_MPG_SCALE, BEV_MI_KWH), c(gas_var, "elec"))
    lin <- sum(w * b[names(w)])
    lin_se <- sqrt(as.numeric(t(w) %*% V[names(w), names(w)] %*% w))
    out$gamma <- g
    out$p_gamma1 <- 2 * pnorm(-abs(lin / lin_se))
    out$stats <- c(out$stats, list(
      `Implied $\\gamma$` = fmt(g[["gamma"]], 2),
      ` ` = paste0("(", fmt(g[["se"]], 2), ")")))
  }
  out$elasticity <- c(
    gas  = if (gas_var %in% names(b)) b[[gas_var]] * mean(data[[gas_var]]) / ybar else NA,
    elec = if ("elec" %in% names(b)) b[["elec"]] * mean(data$elec) / ybar else NA)
  out$stats[["Mean of outcome"]] <- fmt(ybar, 2)
  out
}

FLAGS <- function(zip = "", year = "", q = "", cy = "", trend = "", covid = "",
                  yq = "") {
  list(`ZIP FE` = zip, `Year FE` = year, `Quarter-of-year FE` = q,
       `County $\\times$ year FE` = cy, `Year $\\times$ quarter FE` = yq,
       `Cubic time trend` = trend, `2020Q2 (COVID) indicator` = covid)
}
FLAG_ROWS <- c("ZIP FE", "Year FE", "Quarter-of-year FE",
               "County $\\times$ year FE", "Cubic time trend",
               "2020Q2 (COVID) indicator")
GAMMA_ROWS <- c("Implied $\\gamma$", " ")
BOTTOM_ROWS <- c("Mean of outcome", "Observations", "Within $R^2$")

PRICES <- c("gas", "elec")
TREND  <- c("t", "I(t^2)", "I(t^3)")

# ---- Table: main BEV specifications ------------------------------------------
specs <- list(
  pooled  = list(rhs = PRICES, fe = NULL, flags = FLAGS()),
  twfe    = list(rhs = PRICES, fe = ~ zip + year + quarter,
                 flags = FLAGS("Yes", "Yes", "Yes")),
  twfe_c  = list(rhs = c(PRICES, CONTROLS), fe = ~ zip + year + quarter,
                 flags = FLAGS("Yes", "Yes", "Yes")),
  base    = list(rhs = c(PRICES, CONTROLS, "covid"), fe = ~ zip + year + quarter,
                 flags = FLAGS("Yes", "Yes", "Yes", covid = "Yes")),
  cy      = list(rhs = c(PRICES, CONTROLS, "covid"),
                 fe = ~ zip + county_year + quarter,
                 flags = FLAGS("Yes", "", "Yes", "Yes", covid = "Yes")),
  trend   = list(rhs = c(PRICES, CONTROLS, "covid", TREND), fe = ~ zip + quarter,
                 flags = FLAGS("Yes", "", "Yes", trend = "Yes", covid = "Yes"))
)
run_specs <- function(y, which = names(specs)) {
  lapply(specs[which], function(s) fit_spec(panel, y, s$rhs, s$fe, s$flags))
}

KEEP   <- c("gas", "elec", "hybrid_share_lag", "log_fleet")
LABELS <- c("Gasoline price (\\$/gal)", "Electricity price (cents/kWh)",
            "Hybrid share of fleet (\\%, $t-1$)",
            "Log registered vehicles ($t-1$)")

bev <- run_specs("bev_w")
write_reg_table(bev, KEEP, LABELS, c(FLAG_ROWS, GAMMA_ROWS, BOTTOM_ROWS),
                file.path(PATHS$tables, "tab_main_bev.tex"), digits = 3)

phev <- run_specs("phev_w", c("base", "cy", "trend"))
write_reg_table(phev, KEEP[1:2], LABELS[1:2],
                c(FLAG_ROWS, BOTTOM_ROWS),
                file.path(PATHS$tables, "tab_phev.tex"), digits = 4)

# ---- Table: robustness around the baseline (main table, column 4) ------------
b_rhs <- c(PRICES, CONTROLS, "covid")
b_fe  <- ~ zip + year + quarter
rob <- list(
  `Baseline`            = bev$base,
  `Single-utility ZIPs` = fit_spec(panel[single_util == TRUE], "bev_w", b_rhs, b_fe),
  `Lagged gas price`    = fit_spec(panel, "bev_w",
                                   c("gas_lag", "elec", CONTROLS, "covid"),
                                   b_fe, gas_var = "gas_lag"),
  `log(1 + sales)`      = fit_spec(panel, "log_bev", b_rhs, b_fe),
  `Not winsorized`      = fit_spec(panel, "bev_per_1k", b_rhs, b_fe),
  `2014--2019`          = fit_spec(panel[year <= 2019], "bev_w",
                                   c(PRICES, CONTROLS), b_fe),
  `Cluster by utility`  = fit_spec(panel, "bev_w", b_rhs, b_fe,
                                   cluster = "main_eiaid"),
  `Year $\\times$ qtr FE` = fit_spec(panel, "bev_w", c(PRICES, CONTROLS),
                                   ~ zip + yq)
)
# Report the lagged gas coefficient on the gasoline row.
lag <- rob$`Lagged gas price`
for (k in c("coef", "se", "p")) names(lag[[k]])[names(lag[[k]]) == "gas_lag"] <- "gas"
rob$`Lagged gas price` <- lag

# County x quarter Poisson model with exposure = registered vehicles.
county_q <- panel[, .(bev = sum(bev), fleet = sum(fleet_lag), gas = mean(gas),
                      elec = weighted.mean(elec, fleet_lag),
                      hybrid_share_lag = weighted.mean(hybrid_share_lag, fleet_lag),
                      covid = max(covid)),
                  by = .(county, year, quarter)]
pois <- glm(bev ~ gas + elec + hybrid_share_lag + covid + factor(county) +
              factor(year) + factor(quarter) + offset(log(fleet)),
            family = quasipoisson(), data = county_q)
V_pois <- sandwich::vcovCL(pois, cluster = ~ county)
gp <- implied_gamma(coef(pois), V_pois, gas = "gas", elec = "elec",
                    mpg = GAS_MPG_SCALE)
rob$`County Poisson` <- list(
  coef = coef(pois), se = sqrt(diag(V_pois)),
  p = lmtest::coeftest(pois, vcov. = V_pois)[, 4], gamma = gp,
  stats = list(Observations = format(nrow(county_q), big.mark = ","),
               `Implied $\\gamma$` = fmt(gp[["gamma"]], 2),
               ` ` = paste0("(", fmt(gp[["se"]], 2), ")")))

write_reg_table(rob, KEEP[1:2], LABELS[1:2],
                c("Observations"),
                file.path(PATHS$tables, "tab_robustness.tex"), digits = 3,
                col_groups = c("Baseline", "Single utility", "Lagged gas",
                               "$\\log(1+y)$", "No winsor.", "2014--19",
                               "Clust.\\ utility", "Yr$\\times$qtr FE",
                               "Poisson"))

# ---- Table: heterogeneity by vehicle density ---------------------------------
# Year x quarter FE absorb every statewide shock (including COVID); density-
# tercile x year FE absorb different adoption trends in urban and rural ZIPs.
# What remains is how each tercile's sales move with within-year price changes,
# relative to the middle tercile.
het_fe <- ~ zip + yq + dens_year
het <- list(
  gas_only = fit_spec(panel, "bev_w",
                      c("gas:low_dens", "gas:high_dens", "elec", CONTROLS),
                      het_fe, flags = list(`ZIP FE` = "Yes",
                      `Year $\\times$ quarter FE` = "Yes",
                      `Density tercile $\\times$ year FE` = "Yes")),
  both     = fit_spec(panel, "bev_w",
                      c("gas:low_dens", "gas:high_dens", "elec",
                        "elec:low_dens", "elec:high_dens", CONTROLS),
                      het_fe, flags = list(`ZIP FE` = "Yes",
                      `Year $\\times$ quarter FE` = "Yes",
                      `Density tercile $\\times$ year FE` = "Yes"))
)
write_reg_table(het,
  c("gas:low_dens", "gas:high_dens", "elec", "low_dens:elec", "high_dens:elec"),
  c("Gasoline price $\\times$ low density", "Gasoline price $\\times$ high density",
    "Electricity price", "Electricity price $\\times$ low density",
    "Electricity price $\\times$ high density"),
  c("ZIP FE", "Year $\\times$ quarter FE", "Density tercile $\\times$ year FE",
    BOTTOM_ROWS),
  file.path(PATHS$tables, "tab_heterogeneity.tex"), digits = 3)

# ---- Key numbers for the report text -----------------------------------------
collect <- function(models, prefix) {
  rbindlist(lapply(names(models), function(k) {
    m <- models[[k]]
    get <- function(v, part) if (v %in% names(m[[part]])) m[[part]][[v]] else NA_real_
    data.table(model = paste0(prefix, k),
               b_gas = get("gas", "coef"), se_gas = get("gas", "se"),
               p_gas = get("gas", "p"),
               b_elec = get("elec", "coef"), se_elec = get("elec", "se"),
               p_elec = get("elec", "p"),
               gamma = if (!is.null(m$gamma)) m$gamma[["gamma"]] else NA_real_,
               gamma_se = if (!is.null(m$gamma)) m$gamma[["se"]] else NA_real_,
               p_gamma1 = if (!is.null(m$p_gamma1)) m$p_gamma1 else NA_real_,
               elas_gas = if (!is.null(m$elasticity)) m$elasticity[["gas"]] else NA_real_,
               elas_elec = if (!is.null(m$elasticity)) {
                 m$elasticity[["elec"]]
               } else NA_real_)
  }))
}
het_rows <- rbindlist(lapply(names(het), function(k) {
  m <- het[[k]]
  data.table(model = paste0("het_", k), term = names(m$coef),
             b = m$coef, se = m$se, p = m$p)
}))
key <- rbindlist(list(collect(bev, "bev_"), collect(phev, "phev_"),
                      collect(rob, "rob_")), fill = TRUE)
key[, mean_bev := mean(panel$bev_w)]
key[, mean_gas := mean(panel$gas)]
key[, mean_elec := mean(panel$elec)]
fwrite(key, file.path(PATHS$tables, "key_numbers.csv"))
fwrite(het_rows, file.path(PATHS$tables, "key_numbers_heterogeneity.csv"))
print(key[, lapply(.SD, function(x) if (is.numeric(x)) signif(x, 3) else x)][
  , .(model, b_gas, se_gas, b_elec, se_elec, gamma, gamma_se, elas_gas, elas_elec)])
print(het_rows[, lapply(.SD, function(x) if (is.numeric(x)) signif(x, 3) else x)])

# ---- Results quoted in the report text (Section 4) ----------------------------
cat("\n== Results quoted in the report ==\n")
cb <- bev$base
cat(sprintf("2020Q2 (COVID) indicator, column 4: %.2f (SE %.2f)\n",
            cb$coef[["covid"]], cb$se[["covid"]]))
cy <- bev$cy
ci <- cy$coef[["elec"]] + c(-1, 1) * qnorm(0.975) * cy$se[["elec"]]
scale_e <- mean(panel$elec) / mean(panel$bev_w)
cat(sprintf("Column 5 electricity: 95%% CI [%.3f, %.3f]; elasticity CI [%.2f, %.2f]\n",
            ci[1], ci[2], ci[1] * scale_e, ci[2] * scale_e))
cat(sprintf("Column 5 gasoline effect per $1/gal as share of mean sales: %.1f%%\n",
            100 * cy$coef[["gas"]] / mean(panel$bev_w)))
phev_mean <- mean(panel$phev_w)
cat(sprintf("PHEV within-year gasoline effect as share of PHEV mean: %.1f%% to %.1f%%\n",
            100 * abs(phev$cy$coef[["gas"]]) / phev_mean,
            100 * abs(phev$base$coef[["gas"]]) / phev_mean))
cat(sprintf("County Poisson electricity: %.1f%% per cent/kWh (SE %.1f%%)\n",
            100 * rob$`County Poisson`$coef[["elec"]],
            100 * rob$`County Poisson`$se[["elec"]]))

message("04_models.R: done")
