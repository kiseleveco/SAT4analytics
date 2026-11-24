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

#' Run a focused drug-exposure characterisation of the study cohorts
#'
#' Runs a targeted \code{CohortDiagnostics::executeDiagnostics()} that
#' characterises every study cohort on drug exposure only, restricted to
#' \code{drugConceptId} and its descendants. Only the temporal cohort
#' characterization module is run; all other modules are switched off. The
#' same 14 temporal windows as \code{\link{runBaselineCharacteristics}} are used.
#'
#' The cohorts must already have been instantiated in \code{cohortTable}, see
#' \code{\link{generateStudyCohorts}}.
#'
#' @param connectionDetails               DatabaseConnector connection details object.
#' @param cdmDatabaseSchema               Schema containing the OMOP CDM tables (read-only).
#' @param vocabularyDatabaseSchema        Schema containing the vocabulary tables
#'   (typically the same as \code{cdmDatabaseSchema}).
#' @param cohortDatabaseSchema            Schema where cohort tables are written.
#' @param cohortTable                     Name of the cohort table.
#' @param databaseId                      Short site identifier used to label outputs.
#' @param databaseName                    Human-readable database name.
#' @param databaseDescription             Longer database description.
#' @param minCellCount                    Minimum cell count for suppression. Default 5.
#' @param drugConceptId                   Concept id(s) to restrict drug exposure to.
#'   Descendants are included.
#' @param exportFolder                    Path where result files will be written.
#'
#' @export
runDrugExposureDiagnostics <- function(connectionDetails,
                                       cdmDatabaseSchema,
                                       vocabularyDatabaseSchema = cdmDatabaseSchema,
                                       cohortDatabaseSchema,
                                       cohortTable,
                                       databaseId,
                                       databaseName        = databaseId,
                                       databaseDescription = databaseId,
                                       minCellCount        = 5,
                                       drugConceptId,
                                       exportFolder) {

  if (missing(drugConceptId) || length(drugConceptId) == 0) {
    stop("drugConceptId is required to run the drug exposure diagnostics.")
  }

  if (!dir.exists(exportFolder)) {
    dir.create(exportFolder, recursive = TRUE)
  }

  # --------------------------------------------------------------------------
  # Cohort definition set for all study cohorts
  # --------------------------------------------------------------------------
  cohortDefinitionSet <- getStudyCohortDefinitionSet()
  cohortDefinitionSet <- applyPostgresqlShmGuard(cohortDefinitionSet, connectionDetails)

  # --------------------------------------------------------------------------
  # Temporal covariate settings: drug exposure only (14 windows)
  # --------------------------------------------------------------------------
  windows <- getTemporalWindows()

  temporalCovariateSettings <- FeatureExtraction::createTemporalCovariateSettings(
    useDrugExposure             = TRUE,           # the ONLY covariate family
    includedCovariateConceptIds = drugConceptId,  # restrict to this concept ...
    addDescendantsToInclude     = TRUE,           # ... and its descendants
    useDistinctIngredientCount  = TRUE,
    temporalStartDays           = windows$start,
    temporalEndDays             = windows$end
  )

  # --------------------------------------------------------------------------
  # Run diagnostics across all study cohorts, characterization module only
  # --------------------------------------------------------------------------
  ParallelLogger::logInfo(
    "Running drug exposure diagnostics for ", nrow(cohortDefinitionSet), " cohorts: ",
    paste(cohortDefinitionSet$cohortId, collapse = ", ")
  )

  CohortDiagnostics::executeDiagnostics(
    cohortDefinitionSet               = cohortDefinitionSet,
    exportFolder                      = exportFolder,
    databaseId                        = databaseId,
    databaseName                      = databaseName,
    databaseDescription               = databaseDescription,
    connectionDetails                 = connectionDetails,
    cdmDatabaseSchema                 = cdmDatabaseSchema,
    cohortDatabaseSchema              = cohortDatabaseSchema,
    cohortTable                       = cohortTable,
    vocabularyDatabaseSchema          = vocabularyDatabaseSchema,
    temporalCovariateSettings         = temporalCovariateSettings,
    runTemporalCohortCharacterization = TRUE,
    runInclusionStatistics            = FALSE,
    runIncludedSourceConcepts         = FALSE,
    runOrphanConcepts                 = FALSE,
    runTimeSeries                     = FALSE,
    runVisitContext                   = FALSE,
    runBreakdownIndexEvents           = FALSE,
    runIncidenceRate                  = FALSE,
    runCohortRelationship             = FALSE,
    minCellCount                      = minCellCount
  )

  ParallelLogger::logInfo(
    "Drug exposure diagnostics complete. Results written to ", exportFolder, "."
  )
  invisible(NULL)
}
