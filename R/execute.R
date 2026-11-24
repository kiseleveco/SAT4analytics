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

#' Execute the SAT4analytics study
#'
#' Runs the full SAT4analytics analysis end to end. Each analytical step is
#' individually switchable so a site can (re)run just part of the study. The
#' steps run in the following order:
#' \enumerate{
#'   \item \strong{generateCohorts} - instantiate the study cohorts on the CDM
#'     with \code{\link{generateStudyCohorts}}.
#'   \item \strong{runDiagnostics} - characterise the study cohorts with
#'     \code{\link{runBaselineCharacteristics}}.
#'   \item \strong{runDrugExposureDiagnostics} - focused drug-exposure
#'     characterisation of the study cohorts with
#'     \code{\link{runDrugExposureDiagnostics}}.
#' }
#'
#' Results are written to \code{outputFolder}: \code{CohortCounts.csv} (and
#' \code{cohortStatistics/} when \code{includeCohortStats = TRUE}) from step 1,
#' \code{BaselineCharacteristics/} from step 2 and
#' \code{drug_exposure_diagnostics/} from step 3.
#'
#' On PostgreSQL hosts with a small \code{/dev/shm} (e.g. Docker), cohort
#' generation can fail with \emph{could not resize shared memory segment ...
#' No space left on device} because parallel query allocates dynamic shared
#' memory there. Set \code{options(SAT4analytics.enablePostgresShmGuard = TRUE)}
#' before calling \code{execute()} to disable parallel query for the session.
#' The guard is off by default and only affects PostgreSQL connections.
#'
#' @param connectionDetails        DatabaseConnector connection details object.
#' @param cdmDatabaseSchema        Schema containing the OMOP CDM tables
#'   (read-only).
#' @param vocabularyDatabaseSchema Schema containing the vocabulary tables
#'   (typically the same as \code{cdmDatabaseSchema}).
#' @param cohortDatabaseSchema     Schema where cohort tables will be written
#'   (needs read / write / delete).
#' @param cohortTable              Base name for the cohort table populated by
#'   \code{\link{generateStudyCohorts}}.
#' @param outputFolder             Path where all result files will be written.
#' @param databaseId               Short database identifier (no spaces).
#' @param databaseName             Human-readable database name.
#' @param databaseDescription      Longer database description.
#' @param minCellCount             Minimum cell count for censoring small counts
#'   in the diagnostics output.
#' @param incrementalCohorts       Logical. Passed to
#'   \code{\link{generateStudyCohorts}} as \code{incremental}.
#' @param includeCohortStats       Logical. Passed to
#'   \code{\link{generateStudyCohorts}}.
#' @param generateCohorts          Logical. Run the cohort generation step.
#' @param runDiagnostics           Logical. Run the baseline characteristics
#'   (diagnostics) step.
#' @param runDrugExposureDiagnostics Logical. Run the focused drug-exposure
#'   characterisation step. Requires \code{drugConceptId}.
#' @param drugConceptId            Concept id(s) to restrict drug exposure to.
#'   Required when \code{runDrugExposureDiagnostics = TRUE}.
#' @param mergeDiagnostics         Merge Baseline and drug Exposure diagnostics
#'
#' @export
execute <- function(connectionDetails,
                    cdmDatabaseSchema,
                    vocabularyDatabaseSchema = cdmDatabaseSchema,
                    cohortDatabaseSchema,
                    cohortTable,
                    outputFolder,
                    databaseId,
                    databaseName        = databaseId,
                    databaseDescription = databaseId,
                    minCellCount               = 5,
                    incrementalCohorts         = TRUE,
                    includeCohortStats         = FALSE,
                    generateCohorts            = TRUE,
                    runDiagnostics             = TRUE,
                    runDrugExposureDiagnostics = TRUE,
                    drugConceptId              = NULL,
                    mergeDiagnostics.          = TRUE) {

  # Fail before any long-running step rather than part-way through the run
  if (runDrugExposureDiagnostics && length(drugConceptId) == 0) {
    stop("drugConceptId is required when runDrugExposureDiagnostics = TRUE.")
  }

  if (!dir.exists(outputFolder)) {
    dir.create(outputFolder, recursive = TRUE)
  }

  # --------------------------------------------------------------------------
  # 1. Generate the study cohorts
  # --------------------------------------------------------------------------
  if (generateCohorts) {
    ParallelLogger::logInfo("Generating study cohorts")
    generateStudyCohorts(
      connectionDetails        = connectionDetails,
      cdmDatabaseSchema        = cdmDatabaseSchema,
      vocabularyDatabaseSchema = vocabularyDatabaseSchema,
      cohortDatabaseSchema     = cohortDatabaseSchema,
      cohortTable              = cohortTable,
      outputFolder             = outputFolder,
      incremental              = incrementalCohorts,
      includeCohortStats       = includeCohortStats
    )
  }

  # --------------------------------------------------------------------------
  # 2. Run CohortDiagnostics (baseline characteristics)
  # --------------------------------------------------------------------------
  if (runDiagnostics) {
    ParallelLogger::logInfo("Running baseline characteristics")
    runBaselineCharacteristics(
      connectionDetails        = connectionDetails,
      cdmDatabaseSchema        = cdmDatabaseSchema,
      vocabularyDatabaseSchema = vocabularyDatabaseSchema,
      cohortDatabaseSchema     = cohortDatabaseSchema,
      cohortTable              = cohortTable,
      databaseId               = databaseId,
      databaseName             = databaseName,
      databaseDescription      = databaseDescription,
      minCellCount             = minCellCount,
      exportFolder             = file.path(outputFolder, "BaselineCharacteristics")
    )
  }

  # --------------------------------------------------------------------------
  # 3. Focused drug-exposure characterisation of the study cohorts
  # --------------------------------------------------------------------------
  if (runDrugExposureDiagnostics) {
    ParallelLogger::logInfo("Running drug-exposure diagnostics")
    runDrugExposureDiagnostics(
      connectionDetails        = connectionDetails,
      cdmDatabaseSchema        = cdmDatabaseSchema,
      vocabularyDatabaseSchema = vocabularyDatabaseSchema,
      cohortDatabaseSchema     = cohortDatabaseSchema,
      cohortTable              = cohortTable,
      databaseId               = databaseId,
      databaseName             = databaseName,
      databaseDescription      = databaseDescription,
      minCellCount             = minCellCount,
      drugConceptId            = drugConceptId,
      exportFolder             = file.path(outputFolder, "drug_exposure_diagnostics")
    )
  }

  if (mergeDiagnostics) {
    ParallelLogger::logInfo("merging Baseline and drug-exposure diagnostics")
    mergeDiagnosticsResults(baselineResults = file.path(outputFolder, "BaselineCharacteristics"),
                            drugExposureResults = file.path(outputFolder, "drug_exposure_diagnostics"),
                            outputFolder = file.path(outputFolder, "merged_diagnostics"),
                            overwrite = TRUE)
  }

  invisible(NULL)
}
