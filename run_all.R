# =============================================================================
# run_all.R -- run the whole project from a clean checkout
#
# Usage (from the repository root):   Rscript run_all.R
#
# Runs every script in R/ in order, each in a fresh R session, and saves its
# console output to output/logs/<script>.log. Stops at the first script that
# fails. Takes well under a minute on a laptop.
# =============================================================================

scripts <- c(
  "01_clean_data.R",     # raw sources -> tidy files in data/processed/
  "02_build_panel.R",    # merge into the ZIP x quarter analysis panel
  "03_descriptives.R",   # summary tables and descriptive figures
  "04_models.R"          # regressions, robustness, heterogeneity
)
log_dir <- file.path("output", "logs")
dir.create(log_dir, recursive = TRUE, showWarnings = FALSE)

for (s in scripts) {
  cat(sprintf("[%s] running %s ...\n", format(Sys.time(), "%H:%M:%S"), s))
  log <- file.path(log_dir, sub("\\.R$", ".log", s))
  status <- system2(file.path(R.home("bin"), "Rscript"), file.path("R", s),
                    stdout = log, stderr = log)
  if (status != 0) stop("Script ", s, " failed; see ", log)
}

# Record the software versions used.
suppressPackageStartupMessages({
  library(data.table); library(estimatr); library(ggplot2)
  library(sandwich); library(lmtest)
})
writeLines(capture.output(sessionInfo()), file.path(log_dir, "sessionInfo.txt"))
cat("Done. Tables are in output/tables, figures in output/figures,",
    "logs in output/logs.\n")
