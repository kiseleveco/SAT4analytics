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
# Credentials are NOT stored in this file. db_user / db_pass come from
# ../credentials.r, which lives outside the repository and is never committed.
# Set the DB_USER / DB_PASSWORD environment variables to override them.
source("../credentials.r")

JDBC <- "~/work"
connectionDetails <- DatabaseConnector::createConnectionDetails(
  dbms        = Sys.getenv("DBMS"),
  user        = Sys.getenv("DB_USER", unset = db_user),
  password    = Sys.getenv("DB_PASSWORD", unset = db_pass),
  server      = Sys.getenv("DB_SERVER"),
  port        = Sys.getenv("DB_PORT"),
  pathToDriver = Sys.getenv("DATABASECONNECTOR_JAR_FOLDER")
)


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
# 5. PostgreSQL /dev/shm guard (opt-in in the package; ON by default here)
# ------------------------------------------------------------------------------
# The HZDR PostgreSQL server runs containerised with a small /dev/shm (Docker
# default 64 MB). Parallel query allocates dynamic shared memory there, and
# the large cohort codeset statements (CREATE TEMP TABLE ... over a big
# UNION ALL on CONCEPT / CONCEPT_ANCESTOR) fail with:
#   ERROR: could not resize shared memory segment "/PostgreSQL.<pid>" ...
#   No space left on device
# With this option TRUE the package prepends "SET max_parallel_workers_per_gather
# = 0" (and related GUCs) to every cohort SQL, so no parallel plan is chosen
# and no shared-memory segment is allocated. Only PostgreSQL connections are
# affected. Set FALSE to switch the guard off.
# ------------------------------------------------------------------------------
options(SAT4analytics.enablePostgresShmGuard = TRUE)

# ------------------------------------------------------------------------------
# 6. Execute the study (loop over all HZDR databases)
# ------------------------------------------------------------------------------
for (db in c("active_biotech", "martini","cdm_freiburg","cdm_munchen", "cdm_florence","cdm_erspc_2023_06",
             "cdm_dresden", "cdm_diamond_2023_06", "cdm_hongkong", "cdm_malmo", "cdm_mirror")) {
    cdmDatabaseSchema        <- db        # read-only CDM
    vocabularyDatabaseSchema <- cdmDatabaseSchema                     # usually same as CDM
    cohortDatabaseSchema     <- paste0(db, "_analysis_results")
    cohortTable              <- "cohortSAT4"

    databaseId          <- db
    databaseName        <- db
    databaseDescription <- db

    outputFolder <- file.path("~/work/output/SAT4_v03", paste0(databaseId))

 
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
    )}
