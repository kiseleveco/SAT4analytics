# Copyright 2026 Observational Health Data Sciences and Informatics
#
# This file is part of PioneerBPA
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

#' Execute the PioneerBPA study
#'
#' Runs the full PioneerBPA analysis end to end. Each analytical step is
#' individually switchable so a site can (re)run just part of the study. The
#' steps run in the following order:
#' \enumerate{
#'   \item \strong{generateCohorts} - instantiate the study cohorts on the CDM
#'     with \code{\link{generateStudyCohorts}}.
#'   \item \strong{createTargetTable} - assemble the study target table with
#'     \code{\link{createTargetTable}}.
#'   \item \strong{createDerivedCohorts} - build the derived cohorts with
#'     \code{\link{createDerivedCohorts}}.
#'   \item \strong{runDiagnostics} - characterise the derived cohorts with
#'     \code{\link{runDerivedCohortDiagnostics}}.
#'   \item \strong{runDrugExposureDiagnostics} - focused drug-exposure
#'     characterisation of the derived cohorts with
#'     \code{\link{runDrugExposureDiagnostics}}.
#'   \item \strong{runIRandTTEAnalysis} - append the target cohorts into the base
#'     cohort table (\code{\link{appendDerivedCohortsToBase}}) and estimate
#'     incidence rates and time-to-event for the safety outcomes with
#'     \code{\link{runIRandTTEAnalysis}}.
#'   \item \strong{runComparativeEffectiveness} - compare denosumab vs
#'     zoledronic acid (propensity-score matched/weighted Cox models) with
#'     \code{\link{runCohortMethodAnalysis}}.
#'   \item \strong{runTreatmentPatterns} - reconstruct dosing regimens and
#'     denosumab/ZA switching with \code{\link{runTreatmentPatternAnalysis}}.
#'   \item \strong{runSensitivity} - build an isolated set of sensitivity
#'     cohorts and report their counts with \code{\link{runSensitivityAnalysis}}.
#' }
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
#' @param cohortTableNew           Name of the derived cohort table.
#' @param targetTable              Name of the study target table.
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
#' @param runDiagnostics           Logical. Run the diagnostics step.
#' @param runDrugExposureDiagnostics Logical. Run the focused drug-exposure
#'   characterisation step.
#' @param packageName              Name of this package.
#' @param drugConceptId            Concept id to restrict drug exposure to.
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
                    minCellCount           = 5,
                    incrementalCohorts     = TRUE,
                    includeCohortStats     = FALSE,
                    generateCohorts        = TRUE,
                    runDiagnostics         = TRUE,
                    runDrugExposureDiagnostics = TRUE,
                    packageName            = "SAT4analytics",
                    drugConceptId
                    ) {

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
  # 4. Run CohortDiagnostics 
  # --------------------------------------------------------------------------
  if (runDiagnostics) {
    ParallelLogger::logInfo("Running derived cohort diagnostics")
    SAT4analytics::runBaselineCharacteristics(
      connectionDetails    = connectionDetails,
      cdmDatabaseSchema    = cdmDatabaseSchema,
      vocabularyDatabaseSchema = cdmDatabaseSchema,
      cohortDatabaseSchema = cohortDatabaseSchema,
      cohortTable       = cohortTable,
      exportFolder         = file.path(outputFolder, "BaselineCharacteristics"),
      databaseId           = databaseId,
      minCellCount         = minCellCount,
      packageName          = packageName,
      drugConceptId        = drugConceptId
    )
  }

  # --------------------------------------------------------------------------
  # 4b. Focused drug-exposure characterisation of the derived cohorts
  # --------------------------------------------------------------------------
  if (runDrugExposureDiagnostics) {
    ParallelLogger::logInfo("Running drug-exposure diagnostics")
    PioneerBPA::runDrugExposureDiagnostics(
      connectionDetails        = connectionDetails,
      cdmDatabaseSchema        = cdmDatabaseSchema,
      vocabularyDatabaseSchema = vocabularyDatabaseSchema,
      cohortDatabaseSchema     = cohortDatabaseSchema,
      cohortTableNew           = cohortTableNew,
      databaseId               = databaseId,
      databaseName             = databaseName,
      databaseDescription      = databaseDescription,
      outputFolder             = outputFolder,
      minCellCount             = minCellCount,
      packageName              = packageName
    )
  }

  # --------------------------------------------------------------------------
  # 5. Run IR and TTE analysis
  # --------------------------------------------------------------------------

  if (runIRandTTEAnalysis){
    PioneerBPA::appendDerivedCohortsToBase(connectionDetails      = connectionDetails,
                                            cdmDatabaseSchema     = cdmDatabaseSchema,
                                            cohortDatabaseSchema  = cohortDatabaseSchema,
                                            cohortTable           = cohortTable,
                                            cohortTableNew        = cohortTableNew,
                                            packageName           = packageName)

    PioneerBPA::runIRandTTEAnalysis(connectionDetails        = connectionDetails,
                                    cdmDatabaseSchema        = cdmDatabaseSchema,
                                    cohortDatabaseSchema     = cohortDatabaseSchema,
                                    cohortTable              = cohortTable,
                                    databaseId               = databaseId,
                                    targetCohortIds          = NULL,
                                    outcomeCohortIds         = NULL,
                                    minCellCount             = minCellCount,
                                    outputFolder             = outputFolder
    )
    }

  # --------------------------------------------------------------------------
  # 6. Comparative effectiveness: denosumab (90210) vs zoledronic acid (90220)
  #    The two arms must co-reside in cohortTable, so the derived cohorts are
  #    appended first (idempotent; a no-op change if step 5 already did it).
  # --------------------------------------------------------------------------
  if (runComparativeEffectiveness) {
    ParallelLogger::logInfo("Running comparative effectiveness analysis")
    PioneerBPA::appendDerivedCohortsToBase(
      connectionDetails    = connectionDetails,
      cdmDatabaseSchema    = cdmDatabaseSchema,
      cohortDatabaseSchema = cohortDatabaseSchema,
      cohortTable          = cohortTable,
      cohortTableNew       = cohortTableNew,
      packageName          = packageName
    )
    PioneerBPA::runCohortMethodAnalysis(
      connectionDetails           = connectionDetails,
      cdmDatabaseSchema           = cdmDatabaseSchema,
      cohortDatabaseSchema        = cohortDatabaseSchema,
      cohortTable                 = cohortTable,
      excludedCovariateConceptIds = excludedCovariateConceptIds,
      psMethod                    = psMethod,
      riskWindowStart             = cmRiskWindowStart,
      riskWindowEnd               = cmRiskWindowEnd,
      minCohortSize               = cmMinCohortSize,
      minOutcomeEvents            = cmMinOutcomeEvents,
      databaseId                  = databaseId,
      minCellCount                = minCellCount,
      outputFolder                = outputFolder,
      packageName                 = packageName
    )
  }

  # --------------------------------------------------------------------------
  # 7. Treatment-pattern (dosing regimen) and denosumab/ZA switch analysis.
  #    Reads administration events (1770/1771) from cohortTable and the arm
  #    cohorts (90210/90220) from cohortTableNew.
  # --------------------------------------------------------------------------
  if (runTreatmentPatterns) {
    ParallelLogger::logInfo("Running treatment-pattern analysis")
    PioneerBPA::runTreatmentPatternAnalysis(
      connectionDetails    = connectionDetails,
      cohortDatabaseSchema = cohortDatabaseSchema,
      drugCohortTable      = cohortTable,
      armCohortTable       = cohortTableNew,
      databaseId           = databaseId,
      outputFolder         = outputFolder,
      minCellCount         = minCellCount,
      packageName          = packageName
    )
  }

  # --------------------------------------------------------------------------
  # 8. Sensitivity cohorts (isolated: own target + derived tables, own folder)
  # --------------------------------------------------------------------------
  if (runSensitivity) {
    ParallelLogger::logInfo("Running sensitivity cohort analysis")
    PioneerBPA::runSensitivityAnalysis(
      connectionDetails    = connectionDetails,
      cohortDatabaseSchema = cohortDatabaseSchema,
      cohortTable          = cohortTable,
      targetMetastasis     = targetMetastasis,
      targetBones          = targetBones,
      bpaZa                = bpaZa,
      bpaDenosumab         = bpaDenosumab,
      bpaAa                = bpaAa,
      bpaAll               = bpaAll,
      adt                  = adt,
      arpi                 = arpi,
      chemo                = chemo,
      databaseId           = databaseId,
      outputFolder         = outputFolder,
      minCellCount         = minCellCount,
      packageName          = packageName
    )
  }

  invisible(NULL)
}
