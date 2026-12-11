# =============================================================================
# 03_descriptives.R
# Summary-statistics tables and descriptive figures for the data section.
# Outputs: output/tables/tab_summary_stats.tex, tab_utility_rates.tex
#          output/figures/fig_elec_prices.pdf, fig_gas_prices.pdf,
#          fig_ev_sales.pdf
# =============================================================================

source(file.path("R", "00_config.R"))
source(file.path("R", "utils.R"))

panel <- fread(file.path(PATHS$processed, "panel_zip_quarter.csv"),
               colClasses = list(character = "zip"))
util_rate <- fread(file.path(PATHS$processed, "elec_price_utility_year.csv"))
gas <- fread(file.path(PATHS$processed, "gas_price_region_quarter.csv"))

# Validated categorical palette (fixed order; see dataviz palette reference).
PAL <- c("#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac")
theme_report <- theme_minimal(base_size = 10) +
  theme(panel.grid.minor = element_blank(),
        panel.grid.major.x = element_blank(),
        legend.position = "none",
        plot.margin = margin(5, 60, 5, 5))

# ---- Table 1: summary statistics ---------------------------------------------
vars <- list(
  c("bev_per_1k",       "New BEVs per 1,000 registered vehicles"),
  c("phev_per_1k",      "New PHEVs per 1,000 registered vehicles"),
  c("p_gas",            "Gasoline price (cents/gal)"),
  c("p_elec",           "Residential electricity price (cents/kWh)"),
  c("cpm_gas",          "Gasoline cost per mile (cents)"),
  c("cpm_elec",         "Electricity cost per mile (cents)"),
  c("hybrid_share_lag", "Hybrid share of fleet, prior year (\\%)"),
  c("fleet_lag",        "Registered light-duty vehicles, prior year")
)
rows <- vapply(vars, function(v) {
  x <- panel[[v[1]]]
  d <- if (v[1] == "fleet_lag") 0 else 2
  paste(v[2], fmt(mean(x), d), fmt(sd(x), d), fmt(min(x), d),
        fmt(median(x), d), fmt(max(x), d), sep = " & ")
}, character(1))
writeLines(c("\\begin{tabular}{lrrrrr}", "\\toprule",
             "Variable & Mean & SD & Min & Median & Max \\\\", "\\midrule",
             paste0(rows, " \\\\"), "\\midrule",
             sprintf(paste0("\\multicolumn{6}{l}{%s ZIP codes $\\times$ 36 quarters ",
                            "(2014Q1--2022Q4) = %s observations} \\\\"),
                     format(uniqueN(panel$zip), big.mark = ","),
                     format(nrow(panel), big.mark = ",")),
             "\\bottomrule", "\\end{tabular}"),
           file.path(PATHS$tables, "tab_summary_stats.tex"))

# ---- Table 2: electricity prices of the largest utilities --------------------
zip_counts <- unique(panel[, .(zip, main_eiaid)])[, .N, by = main_eiaid]
big <- zip_counts[order(-N)][1:8]
ut <- merge(util_rate[year %in% c(YEAR_START, 2018L, YEAR_END)], big,
            by.x = "eiaid", by.y = "main_eiaid")
ut_w <- dcast(ut, eiaid + utility_name + ownership + N ~ year, value.var = "p_elec")
setorder(ut_w, -N)
yc <- as.character(c(YEAR_START, 2018L, YEAR_END))
ut_w[, change := get(yc[3]) - get(yc[1])]
ut_rows <- ut_w[, paste(gsub("&", "\\\\&", utility_name), ownership, N,
                        fmt(get(yc[1]), 1), fmt(get(yc[2]), 1), fmt(get(yc[3]), 1),
                        sprintf("%+.1f", change), sep = " & ")]
writeLines(c("\\begin{tabular}{llrrrrr}", "\\toprule",
             sprintf("Utility & Ownership & ZIPs & %s & %s & %s & Change \\\\",
                     yc[1], yc[2], yc[3]), "\\midrule",
             paste0(ut_rows, " \\\\"), "\\bottomrule", "\\end{tabular}"),
           file.path(PATHS$tables, "tab_utility_rates.tex"))

# ---- Table 3: identifying variation left after fixed effects -----------------
# Standard deviation of each price after partialling out the fixed effects
# used in the regressions. This shows where identification comes from.
fe_sets <- list(
  "None"                              = list(),
  "ZIP + year + quarter-of-year"      = list(panel$zip, panel$year, panel$quarter),
  "ZIP + county$\\times$year + quarter" = list(panel$zip, paste(panel$county, panel$year),
                                             panel$quarter),
  "ZIP + year$\\times$quarter"         = list(panel$zip, panel$yq)
)
var_rows <- vapply(names(fe_sets), function(nm) {
  fes <- fe_sets[[nm]]
  sd_after <- function(x) if (length(fes) == 0) sd(x) else sd(demean_fe(x, fes))
  paste(nm, fmt(sd_after(panel$p_gas), 1), fmt(sd_after(panel$p_elec), 2),
        sep = " & ")
}, character(1))
writeLines(c("\\begin{tabular}{lcc}", "\\toprule",
             paste("Fixed effects removed & Gasoline (cents/gal)",
                   "& Electricity (cents/kWh) \\\\"),
             "\\midrule", paste0(var_rows, " \\\\"), "\\bottomrule", "\\end{tabular}"),
           file.path(PATHS$tables, "tab_variation.tex"))

# ---- Figure 1: electricity prices of the five largest utilities --------------
top5 <- big$main_eiaid[1:5]
short <- c("14328" = "PG&E", "17609" = "SCE", "16609" = "SDG&E",
           "11208" = "LADWP", "16534" = "SMUD")
f1 <- util_rate[eiaid %in% top5 & year %between% c(2013L, 2023L)]
f1[, label := short[as.character(eiaid)]]
f1[is.na(label), label := utility_name]
f1[, label := factor(label, levels = unique(f1[order(match(eiaid, top5)), label]))]
end1 <- f1[year == max(year)]
p1 <- ggplot(f1, aes(year, p_elec, colour = label)) +
  geom_line(linewidth = 0.7) + geom_point(size = 1.3) +
  geom_text(data = end1, aes(label = label), hjust = -0.15, size = 3.2,
            colour = "grey20", show.legend = FALSE) +
  scale_colour_manual(values = PAL) +
  scale_x_continuous(breaks = seq(2013, 2023, 2)) +
  coord_cartesian(clip = "off") +
  labs(x = NULL, y = "Average residential price (cents/kWh)") + theme_report
ggsave(file.path(PATHS$figures, "fig_elec_prices.pdf"), p1, width = 6, height = 3.4)

# ---- Figure 2: gasoline prices by region, quarterly -------------------------
f2 <- gas[gas_region %in% c("CA", "LA", "SF") & year %between% c(YEAR_START, YEAR_END)]
f2[, t := year + (quarter - 1) / 4]
f2[, label := c(CA = "California", LA = "Los Angeles", SF = "San Francisco")[gas_region]]
end2 <- f2[t == max(t)]
end2[, y_lab := p_gas + c(-8, 0, 8)[match(gas_region, c("LA", "CA", "SF"))]]
p2 <- ggplot(f2, aes(t, p_gas / 100, colour = label)) +
  geom_line(linewidth = 0.7) +
  geom_text(data = end2, aes(y = y_lab / 100, label = label), hjust = -0.1,
            size = 3.2, colour = "grey20") +
  scale_colour_manual(values = PAL[c(1, 2, 3)]) +
  scale_x_continuous(breaks = YEAR_START:YEAR_END) +
  coord_cartesian(clip = "off") +
  labs(x = NULL, y = "Retail regular gasoline ($/gal)") + theme_report
ggsave(file.path(PATHS$figures, "fig_gas_prices.pdf"), p2, width = 6, height = 3.4)

# ---- Figure 3: new EV sales per 1,000 registered vehicles --------------------
f3 <- panel[, .(BEV = 1000 * sum(bev) / sum(fleet_lag),
                PHEV = 1000 * sum(phev) / sum(fleet_lag)), by = .(year, quarter)]
f3 <- melt(f3, id.vars = c("year", "quarter"), variable.name = "type")
f3[, t := year + (quarter - 1) / 4]
end3 <- f3[t == max(t)]
p3 <- ggplot(f3, aes(t, value, colour = type)) +
  geom_line(linewidth = 0.7) +
  geom_text(data = end3, aes(label = type), hjust = -0.2, size = 3.2,
            colour = "grey20") +
  scale_colour_manual(values = PAL[c(1, 2)]) +
  scale_x_continuous(breaks = YEAR_START:YEAR_END) +
  coord_cartesian(clip = "off") +
  labs(x = NULL, y = "New sales per 1,000 registered vehicles") + theme_report
ggsave(file.path(PATHS$figures, "fig_ev_sales.pdf"), p3, width = 6, height = 3.4)

# ---- Descriptive facts quoted in the report (Section 2) -----------------------
cat("\n== Descriptive facts quoted in the report ==\n")
# Fleet is summed over the four quarters, so this is a per-quarter rate.
rate <- panel[, .(bev_per_1k = 1000 * sum(bev) / sum(fleet_lag)), by = year]
cat("Statewide new BEVs per 1,000 registered vehicles per quarter, by year:\n")
print(rate[, .(year, bev_per_1k = round(bev_per_1k, 2))])
cat(sprintf("Mean cost per mile: gasoline %.1f cents, electricity %.1f cents\n",
            mean(panel$cpm_gas), mean(panel$cpm_elec)))
cat(sprintf("Quarterly gasoline price range: $%.2f to $%.2f per gallon\n",
            min(panel$p_gas) / 100, max(panel$p_gas) / 100))
sd_raw <- sd(panel$p_elec)
sd_fe  <- sd(demean_fe(panel$p_elec, list(panel$zip, panel$year, panel$quarter)))
cat(sprintf("Electricity price variation left after ZIP, year, quarter FE: %.1f%%\n",
            100 * sd_fe / sd_raw))

message("03_descriptives.R: done")
