# =============================================================================
# utils.R
# Small helper functions shared across scripts. Each function does one thing
# and is documented with its inputs and output.
# =============================================================================

#' Check a condition and stop with an informative message if it fails.
#'
#' @param cond Logical scalar that must be TRUE.
#' @param msg  Character message shown when the check fails.
assert_that <- function(cond, msg) {
  if (!isTRUE(cond)) stop("Data check failed: ", msg, call. = FALSE)
  invisible(TRUE)
}

#' Is a 5-digit code a California ZIP code (90001-96162)?
#'
#' @param zip Character vector of ZIP codes.
#' @return Logical vector.
is_ca_zip <- function(zip) {
  grepl("^[0-9]{5}$", zip) & suppressWarnings(as.integer(zip)) >= 90001L &
    suppressWarnings(as.integer(zip)) <= 96162L
}

#' Implied relative valuation of electricity vs gasoline costs (gamma).
#'
#' Converts the price coefficients into effects of a 1 cent/mile change in
#' operating cost and takes their ratio, as in Bushnell et al. (2022):
#'   gamma = (b_elec * BEV_MI_KWH) / (-b_gas * ICE_MPG).
#' A 1 cent/mile rise in gasoline cost needs a ICE_MPG cent/gal price rise; a
#' 1 cent/mile rise in electricity cost needs a BEV_MI_KWH cent/kWh rise.
#' gamma = 1 means consumers weigh the two operating costs equally; gamma < 1
#' means they under-weight electricity costs. The standard error uses the
#' delta method.
#'
#' @param b     Named coefficient vector.
#' @param V     Variance-covariance matrix of b.
#' @param gas   Name of the gasoline price coefficient (cents/gal).
#' @param elec  Name of the electricity price coefficient (cents/kWh).
#' @return Named numeric vector: gamma, se.
implied_gamma <- function(b, V, gas, elec,
                          mpg = ICE_MPG, mi_kwh = BEV_MI_KWH) {
  bg <- b[[gas]]
  be <- b[[elec]]
  gamma <- -(be * mi_kwh) / (bg * mpg)
  # Gradient of gamma with respect to (bg, be)
  grad <- c((be * mi_kwh) / (bg^2 * mpg), -mi_kwh / (bg * mpg))
  Vsub <- V[c(gas, elec), c(gas, elec)]
  se <- sqrt(as.numeric(t(grad) %*% Vsub %*% grad))
  c(gamma = gamma, se = se)
}

#' Remove fixed effects from a variable by alternating projections.
#'
#' Used to measure how much of a price's variation is left for identification
#' after the fixed effects are absorbed.
#'
#' @param x       Numeric vector.
#' @param fe_list List of grouping vectors (same length as x).
#' @param tol     Convergence tolerance.
#' @return Numeric vector of residuals.
demean_fe <- function(x, fe_list, tol = 1e-10, max_iter = 1000L) {
  r <- x - mean(x)
  for (it in seq_len(max_iter)) {
    r_old <- r
    for (g in fe_list) r <- r - ave(r, g)
    if (max(abs(r - r_old)) < tol) break
  }
  r
}

#' Format a number with a fixed number of decimals (character output).
fmt <- function(x, digits = 3) {
  ifelse(is.na(x), "", formatC(x, format = "f", digits = digits, big.mark = ","))
}

#' Significance stars from p-values (10%, 5%, 1%).
stars <- function(p) {
  ifelse(is.na(p), "", ifelse(p < 0.01, "***", ifelse(p < 0.05, "**",
                                                       ifelse(p < 0.10, "*", ""))))
}

#' Write a regression table (booktabs LaTeX) from a list of model summaries.
#'
#' @param models   Named list. Each element is a list with: coef (named vector),
#'                 se (named vector), p (named vector) and stats (named list of
#'                 character values shown at the bottom, e.g. N, R2, FE flags).
#' @param keep     Character vector of coefficient names to report, in order.
#' @param labels   Character vector of row labels for `keep`.
#' @param stat_rows Character vector of names of `stats` to report, in order.
#' @param file     Output .tex path.
#' @param digits   Decimals for coefficients.
#' @param col_groups Optional character vector of header labels for columns.
write_reg_table <- function(models, keep, labels, stat_rows, file,
                            digits = 3, col_groups = NULL) {
  k <- length(models)
  lines <- c(sprintf("\\begin{tabular}{l%s}", strrep("c", k)), "\\toprule")
  if (!is.null(col_groups)) {
    lines <- c(lines, paste0(" & ", paste(col_groups, collapse = " & "), " \\\\"))
  }
  lines <- c(lines,
             paste0(" & ", paste(sprintf("(%d)", seq_len(k)), collapse = " & "),
                    " \\\\"), "\\midrule")
  for (i in seq_along(keep)) {
    v <- keep[i]
    est <- vapply(models, function(m) {
      if (v %in% names(m$coef)) paste0(fmt(m$coef[[v]], digits), stars(m$p[[v]]))
      else ""
    }, character(1))
    se <- vapply(models, function(m) {
      if (v %in% names(m$se)) paste0("(", fmt(m$se[[v]], digits), ")") else ""
    }, character(1))
    lines <- c(lines, paste0(labels[i], " & ", paste(est, collapse = " & "), " \\\\"),
               paste0(" & ", paste(se, collapse = " & "), " \\\\"))
  }
  lines <- c(lines, "\\midrule")
  for (s in stat_rows) {
    vals <- vapply(models, function(m) {
      if (!is.null(m$stats[[s]])) as.character(m$stats[[s]]) else ""
    }, character(1))
    lines <- c(lines, paste0(s, " & ", paste(vals, collapse = " & "), " \\\\"))
  }
  lines <- c(lines, "\\bottomrule", "\\end{tabular}")
  writeLines(lines, file)
  invisible(lines)
}

#' Collect what write_reg_table needs from an estimatr::lm_robust fit.
#'
#' @param fit   An lm_robust object.
#' @param stats Named list of extra character values for the bottom rows.
#' @return List with coef, se, p, stats, vcov.
tidy_fit <- function(fit, stats = list()) {
  list(coef = coef(fit), se = fit$std.error, p = fit$p.value,
       vcov = vcov(fit),
       stats = c(list(Observations = format(fit$nobs, big.mark = ","),
                      `Within $R^2$` = if (!is.null(fit$proj_r.squared))
                        fmt(fit$proj_r.squared, 3) else fmt(fit$r.squared, 3)),
                 stats))
}
