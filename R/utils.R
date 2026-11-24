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

# Internal helpers shared by generateStudyCohorts(), runBaselineCharacteristics()
# and runDrugExposureDiagnostics(). Not exported.

# Load the study cohort definition set shipped in the package.
#
# getCohortDefinitionSet reads CohortsToCreate.csv (columns cohortId and
# cohortName) and pairs each row with its JSON (inst/cohorts/{cohortId}.json)
# and SQL (inst/sql/sql_server/{cohortId}.sql). Every function that needs the
# study cohorts goes through here so they all see the same cohorts and the same
# CSV layout.
getStudyCohortDefinitionSet <- function() {
  settingsFileName <- system.file("settings", "CohortsToCreate.csv",
                                  package = "SAT4analytics")
  jsonFolder       <- system.file("cohorts", package = "SAT4analytics")
  sqlFolder        <- system.file("sql", "sql_server", package = "SAT4analytics")

  if (!nzchar(settingsFileName) || !nzchar(jsonFolder) || !nzchar(sqlFolder)) {
    stop(
      "Cohort definitions not found in the SAT4analytics package. Verify ",
      "inst/settings/CohortsToCreate.csv, inst/cohorts/, and ",
      "inst/sql/sql_server/ exist and that the package was reinstalled."
    )
  }

  cohortDefinitionSet <- CohortGenerator::getCohortDefinitionSet(
    settingsFileName     = settingsFileName,
    jsonFolder           = jsonFolder,
    sqlFolder            = sqlFolder,
    cohortFileNameFormat = "%s",
    cohortFileNameValue  = c("cohortId")
  )

  if (nrow(cohortDefinitionSet) == 0) {
    stop(
      "No cohorts found. Verify inst/settings/CohortsToCreate.csv, ",
      "inst/cohorts/, and inst/sql/sql_server/ are populated."
    )
  }

  cohortDefinitionSet
}

# -----------------------------------------------------------------------------
# PostgreSQL /dev/shm guard
# -----------------------------------------------------------------------------

`%||%` <- function(x, y) if (is.null(x)) y else x

# On containerised PostgreSQL hosts /dev/shm is small (the Docker default is
# 64 MB) and shared by every backend. Parallel query allocates its dynamic
# shared memory (DSM) segments there: tuple queues for Gather nodes and the
# shared hash table for parallel hash joins. The CirceR-generated cohort SQL
# starts with a CREATE TEMP TABLE ... AS SELECT over a large UNION ALL of
# CONCEPT / CONCEPT_ANCESTOR lookups, which PostgreSQL plans as a Parallel
# Append with a parallel hash join. When /dev/shm is exhausted the statement
# fails with:
#   ERROR: could not resize shared memory segment "/PostgreSQL.<pid>" to
#   <n> bytes: No space left on device
# The OS and server configuration cannot be changed from inside the package,
# so for PostgreSQL connections we can disable parallel query for the session
# by prepending the relevant GUCs to the cohort SQL. CohortGenerator renders
# and executes the whole cohort SQL as one multi-statement batch on one
# connection, so the SETs are already in effect when the CREATE TEMP TABLE is
# planned and no DSM segment is ever allocated.
#
# The guard is OPT-IN and off by default: enable it with
#   options(SAT4analytics.enablePostgresShmGuard = TRUE)
# (see extras/codeToRun.R) only on PostgreSQL sites that hit the error above.
postgresqlShmGuardSql <- function() {
  paste(
    "SET max_parallel_workers_per_gather = 0;",
    "SET max_parallel_workers = 0;",
    "SET parallel_setup_cost = 100000000000;",
    "SET parallel_tuple_cost = 100000000000;",
    sep = "\n"
  )
}

# Prepend the guard to every cohort's SQL. The guard is NOT applied by default;
# it is enabled explicitly with options(SAT4analytics.enablePostgresShmGuard = TRUE)
# and only takes effect when connecting to PostgreSQL (other dialects such as
# Redshift do not recognise these GUCs and would fail on the SET statements).
#
# Note: when enabled, the prefix changes the SQL checksum CohortGenerator
# stores for incremental mode, so the first guarded run regenerates all
# cohorts once; subsequent incremental runs are unaffected.
applyPostgresqlShmGuard <- function(cohortDefinitionSet, connectionDetails) {
  if (!isTRUE(getOption("SAT4analytics.enablePostgresShmGuard", FALSE))) {
    return(cohortDefinitionSet)
  }
  if (tolower(connectionDetails$dbms %||% "") != "postgresql") {
    return(cohortDefinitionSet)
  }
  cohortDefinitionSet$sql <- paste0(postgresqlShmGuardSql(), "\n", cohortDefinitionSet$sql)
  cohortDefinitionSet
}

# Temporal windows (14) used by every characterisation. Each window is the
# pair temporalStartDays[i] .. temporalEndDays[i], relative to the cohort start.
getTemporalWindows <- function() {
  list(
    start = c(
      -9999, # anytime prior
       -365, # long term prior
       -180, # medium term prior
        -30, # short term prior
       -365, # one year prior to -31
        -30, # 30 days prior, not including day 0
          0, # index date only
          1, # 1 day after to day 30
         31, # 31 days after to day 365
      -9999, # any time prior to any time future
        -30, # 30 days prior to 9999 days after
        -30, # 30 days prior to 365 days after
        -30, # 30 days prior to 180 days after
        -30  # 30 days prior to 30 days after
    ),
    end = c(
         0, # anytime prior
         0, # long term prior
         0, # medium term prior
         0, # short term prior
       -31, # one year prior to -31
        -1, # 30 days prior, not including day 0
         0, # index date only
        30, # 1 day after to day 30
       365, # 31 days after to day 365
      9999, # any time prior to any time future
      9999, # all after
       365,
       180,
        30
    )
  )
}
