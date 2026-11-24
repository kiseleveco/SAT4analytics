# SAT4analytics

Cohort generation and baseline characterization on the OMOP Common Data Model
for the Studyathon 4.0 prostate cancer study. Instantiates the study cohorts
with `CohortGenerator` and characterizes them with `CohortDiagnostics` and
`FeatureExtraction`, including a focused drug-exposure characterization.
`SAT4analytics::execute()` runs the full workflow end to end; each step can
also be run on its own (`generateStudyCohorts()`, `runBaselineCharacteristics()`,
`runDrugExposureDiagnostics()`, `mergeDiagnosticsResults()`).

## Running from the command line

1. Install the package

   ```
   cd ~/work/SAT4analytics
   R -e 'renv::install(".")'
   ```

2. Run the package

   ```
   Rscript extras/codeToRunHZDR.R
   ```

3. Zip the results

   ```
   tar -czf ~/work/output/output_XXX.tar.gz ~/work/output/SAT4_vXXX/
   ```

## Site configuration

- `extras/codeToRunHZDR.R` — HZDR run, loops over all CDM schemas
  (`active_biotech`, `cdm_dresden`, `cdm_hongkong`, ...). Credentials come
  from `../credentials.r` (outside the repository) or the `DB_USER` /
  `DB_PASSWORD` environment variables — never stored in the script. The
  PostgreSQL `/dev/shm` guard is ON by default here:
  `options(SAT4analytics.enablePostgresShmGuard = TRUE)`.
- `extras/codeToRun.R` — template for other sites (e.g. MarketScan on
  Redshift). The guard defaults to `FALSE` and only ever affects PostgreSQL
  connections.
