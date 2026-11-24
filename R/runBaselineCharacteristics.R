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

#' Run cohort diagnostics for all study cohorts
#'
#' Executes \code{CohortDiagnostics::executeDiagnostics()} across every cohort
#' in the study cohort definition set (\code{inst/settings/CohortsToCreate.csv}).
#' Running all cohorts together allows side-by-side comparison in the
#' Diagnostics Explorer. The cohorts must already have been instantiated in
#' \code{cohortTable}, see \code{\link{generateStudyCohorts}}.
#'
#' Modules run:
#' \itemize{
#'   \item Temporal cohort characterization (demographics, comorbidities, drugs)
#'   \item Index event breakdown (formulation / dosing interval)
#'   \item Inclusion statistics
#'   \item Visit context
#'   \item Cohort relationship
#'   \item Incidence rate
#' }
#'
#' Results are exported as a zip file to \code{exportFolder} and can be viewed
#' with \code{CohortDiagnostics::launchDiagnosticsExplorer()}. For a focused
#' characterisation of drug exposure only, see
#' \code{\link{runDrugExposureDiagnostics}}.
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
#' @param exportFolder                    Path where result files will be written.
#'
#' @export
runBaselineCharacteristics <- function(connectionDetails,
                                       cdmDatabaseSchema,
                                       vocabularyDatabaseSchema = cdmDatabaseSchema,
                                       cohortDatabaseSchema,
                                       cohortTable,
                                       databaseId,
                                       databaseName        = databaseId,
                                       databaseDescription = databaseId,
                                       minCellCount        = 5,
                                       exportFolder) {

  if (!dir.exists(exportFolder)) {
    dir.create(exportFolder, recursive = TRUE)
  }

  # --------------------------------------------------------------------------
  # Cohort definition set for all study cohorts
  # --------------------------------------------------------------------------
  cohortDefinitionSet <- getStudyCohortDefinitionSet()
  cohortDefinitionSet <- applyPostgresqlShmGuard(cohortDefinitionSet, connectionDetails)

  # --------------------------------------------------------------------------
  # Temporal covariate settings (14 windows)
  # --------------------------------------------------------------------------
  windows <- getTemporalWindows()

  temporalCovariateSettings <- FeatureExtraction::createTemporalCovariateSettings(
    useDemographicsGender               = TRUE,
    useDemographicsAge                  = TRUE,
    useDemographicsAgeGroup             = TRUE,
    useDemographicsRace                 = TRUE,
    useDemographicsEthnicity            = TRUE,
    useDemographicsIndexYear            = TRUE,
    useDemographicsIndexMonth           = TRUE,
    useDemographicsIndexYearMonth       = TRUE,
    useDemographicsPriorObservationTime = TRUE,
    useDemographicsPostObservationTime  = TRUE,
    useDemographicsTimeInCohort         = TRUE,
    useConditionOccurrence              = TRUE,
    useProcedureOccurrence              = TRUE,
    useDrugEraStart                     = TRUE,
    useMeasurement                      = TRUE,
    useConditionEraStart                = TRUE,
    useConditionEraOverlap              = TRUE,
    useConditionEraGroupStart           = FALSE, # https://github.com/OHDSI/FeatureExtraction/issues/144
    useConditionEraGroupOverlap         = TRUE,
    useDrugExposure                     = FALSE, # too many concept IDs
    useDrugEraOverlap                   = FALSE,
    useDrugEraGroupStart                = FALSE, # https://github.com/OHDSI/FeatureExtraction/issues/144
    useDrugEraGroupOverlap              = TRUE,
    useObservation                      = TRUE,
    useVisitConceptCount                = TRUE,
    useVisitCount                       = TRUE,
    useDeviceExposure                   = TRUE,
    useCharlsonIndex                    = TRUE,
    useDcsi                             = TRUE,
    useChads2                           = TRUE,
    useChads2Vasc                       = TRUE,
    useHfrs                             = FALSE,
    temporalStartDays                   = windows$start,
    temporalEndDays                     = windows$end
  )

  # --------------------------------------------------------------------------
  # Run diagnostics across all study cohorts
  # --------------------------------------------------------------------------
  ParallelLogger::logInfo(
    "Running cohort diagnostics for ", nrow(cohortDefinitionSet), " cohorts: ",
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
    runBreakdownIndexEvents           = TRUE,
    runInclusionStatistics            = TRUE,
    runVisitContext                   = TRUE,
    runCohortRelationship             = TRUE,
    runIncidenceRate                  = TRUE,
    runOrphanConcepts                 = FALSE,
    runTimeSeries                     = FALSE,
    minCellCount                      = minCellCount
  )

  ParallelLogger::logInfo(
    "Cohort diagnostics complete. Results written to ", exportFolder,
    ". Load with CohortDiagnostics::launchDiagnosticsExplorer()."
  )
  invisible(NULL)
}
