# Copyright 2026 Observational Health Data Sciences and Informatics
#
# This file is part of SAT4analytics
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# ==============================================================================
# SAT4analytics - study execution script
#
# This is the single file a site edits and runs to execute the study. Fill in
# the site-specific parameters below, then call SAT4analytics::execute().
# ==============================================================================

library(SAT4analytics)

# ------------------------------------------------------------------------------
# 1. Site-specific database connection  (edit these for every site)
# ------------------------------------------------------------------------------
source("../credentials.r")

JDBC <- "/home/a_kiselev/Jdbc"
connectionDetails <- DatabaseConnector::createConnectionDetails(
  dbms        = DBMS,
  user        = USER,
  password    = PASSWORD,
  server      = SERVER,
  port        = DB_PORT,
  pathToDriver = JDBC
)

# ------------------------------------------------------------------------------
# 2. Schema and table names
# ------------------------------------------------------------------------------
cdmDatabaseSchema        <- "marketscan_ccaemdcr_prod_merged"         # read-only CDM
vocabularyDatabaseSchema <- cdmDatabaseSchema                     # usually same as CDM
cohortDatabaseSchema     <- "marketscan_ccaemdcr_aug2025_results" # write-enabled; needs read/write/delete
cohortTable              <- "cohortSAT4"

databaseId          <- "MarketScan_combined_2026"           # short identifier, no spaces
databaseName        <- "MarketScan combined 2026"
databaseDescription <- "MarketScan combined 2026"

outputFolder <- file.path("/home/a_kiselev/output", paste0(databaseId, "_SAT4_v0.3"))

# Temp table emulation (Oracle / some Spark configs)
options(sqlRenderTempEmulationSchema = NULL)

# ------------------------------------------------------------------------------
# 3. drugConceptId for drug exposure diagnostics
# ------------------------------------------------------------------------------
drugConceptId <- c(21603812, 21604147)

# ------------------------------------------------------------------------------
# 4. Run options
# ------------------------------------------------------------------------------
includeCohortStats <- TRUE
incrementalCohorts <- FALSE
generateCohorts <- TRUE
runDiagnostics <- TRUE
runDrugExposureDiagnostics <- TRUE
mergeDiagnostics <- TRUE

# ------------------------------------------------------------------------------
# 5. Optional guard: PostgreSQL hosts with a small /dev/shm (e.g. Docker,
#    default 64 MB). Parallel query allocates dynamic shared memory there,
#    and the large cohort codeset statements (CREATE TEMP TABLE ... over a
#    big UNION ALL on CONCEPT / CONCEPT_ANCESTOR) can fail with:
#      ERROR: could not resize shared memory segment "/PostgreSQL.<pid>" ...
#      No space left on device
#    When enabled, the package prepends "SET max_parallel_workers_per_gather
#    = 0" (and related GUCs) to every cohort SQL so no parallel plan is
#    chosen and no shared-memory segment is allocated.
#    - Only affects PostgreSQL connections; other DBMS (e.g. Redshift) are
#      never modified, so leaving this FALSE is always safe.
#    - Default FALSE: the guard is NOT applied unless you opt in here.
#    - Set TRUE only on a PostgreSQL site that actually hits the error above.
# ------------------------------------------------------------------------------
options(SAT4analytics.enablePostgresShmGuard = FALSE)

# ------------------------------------------------------------------------------
# 6. Execute the study
# ------------------------------------------------------------------------------
SAT4analytics::execute(
  connectionDetails        = connectionDetails,
  cdmDatabaseSchema        = cdmDatabaseSchema,
  vocabularyDatabaseSchema = vocabularyDatabaseSchema,
  cohortDatabaseSchema     = cohortDatabaseSchema,
  cohortTable              = cohortTable,
  outputFolder             = outputFolder,
  databaseId               = databaseId,
  databaseName             = databaseName,
  databaseDescription      = databaseDescription,
  incrementalCohorts       = incrementalCohorts,
  includeCohortStats       = includeCohortStats,
  generateCohorts          = generateCohorts,
  runDiagnostics           = runDiagnostics,
  runDrugExposureDiagnostics = runDrugExposureDiagnostics,
  drugConceptId            = drugConceptId,
  mergeDiagnostics         = mergeDiagnostics
)

