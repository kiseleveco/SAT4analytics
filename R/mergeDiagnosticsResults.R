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

#' Merge the baseline and drug-exposure diagnostics results into one file
#'
#' \code{\link{runBaselineCharacteristics}} and
#' \code{\link{runDrugExposureDiagnostics}} each write their own
#' \code{Results_<databaseId>.zip}. Both zips describe the same database and the
#' same cohorts, so they cannot simply be loaded side by side:
#' \code{CohortDiagnostics::uploadResults()} (used by
#' \code{CohortDiagnostics::createMergedResultsFile()}) first deletes everything
#' already stored for that \code{database_id}, so whichever zip is loaded last
#' silently replaces the other. This function combines the two zips into a
#' single \code{Results_<databaseId>.zip} that the Diagnostics Explorer shows as
#' one database, with the baseline characterisation and the drug-exposure
#' characterisation side by side.
#'
#' How the tables are combined, using the primary keys of the CohortDiagnostics
#' results data model:
#' \itemize{
#'   \item Tables found in only one of the two zips (for example incidence
#'     rates, index event breakdown and visit context, which only the baseline
#'     run produces) are copied unchanged.
#'   \item Tables found in both zips are combined by primary key. Where both
#'     zips hold the same key, the \strong{baseline row is kept}.
#'   \item \strong{Baseline covariates are never overwritten.} A covariate is
#'     identified by its \code{covariate_id}. Every \code{covariate_id} present
#'     in the baseline \code{temporal_covariate_ref} is left exactly as the
#'     baseline run wrote it, and the drug-exposure rows for that covariate are
#'     dropped from \code{temporal_covariate_ref},
#'     \code{temporal_covariate_value} and
#'     \code{temporal_covariate_value_dist} together, so values from the two
#'     runs are never mixed under one covariate. Only drug-exposure covariates
#'     that do not exist in the baseline results are added. A warning reports
#'     how many were skipped.
#'   \item The two runs must use the same temporal windows
#'     (\code{temporal_time_ref}); otherwise the function stops, since
#'     covariate values are keyed on \code{time_id}.
#' }
#' A warning is given when rows with the same key hold different values in the
#' two zips for a table that should be identical in both runs, for example
#' cohort counts that differ because the cohorts were regenerated between the
#' two runs.
#'
#' The merged zip is meant to be the only zip in its folder. Point
#' \code{CohortDiagnostics::createMergedResultsFile()} at the folder holding it,
#' not at a parent folder that also contains the two original zips, because
#' that function loads every zip it finds.
#'
#' @param baselineResults      Result of \code{\link{runBaselineCharacteristics}}:
#'   either the path to its \code{Results_<databaseId>.zip}, or the export
#'   folder containing exactly one such zip.
#' @param drugExposureResults  Result of \code{\link{runDrugExposureDiagnostics}}:
#'   either the path to its \code{Results_<databaseId>.zip}, or the export
#'   folder containing exactly one such zip.
#' @param outputFolder         Folder where the merged
#'   \code{Results_<databaseId>.zip} is written. Created if needed.
#' @param overwrite            Logical. Replace the merged zip if it already
#'   exists. Default \code{FALSE}.
#'
#' @return Invisibly, a list with \code{zipFile} (path to the merged zip) and
#'   \code{summary} (a data frame with, per table, the number of rows in each
#'   input, the number of drug-exposure rows added and the number skipped
#'   because the baseline already had them).
#'
#' @examples
#' \dontrun{
#' merged <- mergeDiagnosticsResults(
#'   baselineResults     = file.path(outputFolder, "BaselineCharacteristics"),
#'   drugExposureResults = file.path(outputFolder, "drug_exposure_diagnostics"),
#'   outputFolder        = file.path(outputFolder, "MergedDiagnostics")
#' )
#'
#' # Build the results database for the Diagnostics Explorer and open it
#' CohortDiagnostics::createMergedResultsFile(
#'   dataFolder   = file.path(outputFolder, "MergedDiagnostics"),
#'   sqliteDbPath = file.path(outputFolder, "MergedDiagnostics.sqlite"),
#'   overwrite    = TRUE
#' )
#' CohortDiagnostics::launchDiagnosticsExplorer(
#'   sqliteDbPath = file.path(outputFolder, "MergedDiagnostics.sqlite")
#' )
#' }
#'
#' @export
mergeDiagnosticsResults <- function(baselineResults,
                                    drugExposureResults,
                                    outputFolder,
                                    overwrite = FALSE) {

  # --------------------------------------------------------------------------
  # 1. Locate the two zips and the output path
  # --------------------------------------------------------------------------
  baselineZip <- findResultsZip(baselineResults, "baselineResults")
  drugZip     <- findResultsZip(drugExposureResults, "drugExposureResults")

  if (normalizePath(baselineZip) == normalizePath(drugZip)) {
    stop("baselineResults and drugExposureResults point to the same file: ", baselineZip)
  }

  if (!dir.exists(outputFolder)) {
    dir.create(outputFolder, recursive = TRUE)
  }
  mergedZip <- file.path(normalizePath(outputFolder), basename(baselineZip))

  if (mergedZip %in% normalizePath(c(baselineZip, drugZip))) {
    stop(
      "outputFolder would overwrite one of the input zips (", mergedZip, "). ",
      "Use a different outputFolder."
    )
  }
  if (file.exists(mergedZip) && !overwrite) {
    stop("File ", mergedZip, " already exists. Set overwrite = TRUE to replace.")
  }

  # --------------------------------------------------------------------------
  # 2. Read every table of both zips as raw text
  # --------------------------------------------------------------------------
  ParallelLogger::logInfo("Reading baseline results from ", baselineZip)
  baseline <- readResultsZip(baselineZip)
  ParallelLogger::logInfo("Reading drug-exposure results from ", drugZip)
  drug <- readResultsZip(drugZip)

  baselineDatabaseId <- baseline[["database"]]$database_id
  drugDatabaseId     <- drug[["database"]]$database_id
  if (is.null(baselineDatabaseId) || is.null(drugDatabaseId)) {
    stop("database.csv with a database_id column is missing from one of the zips.")
  }
  if (!setequal(baselineDatabaseId, drugDatabaseId)) {
    stop(
      "The two zips are from different databases (baseline: ",
      paste(baselineDatabaseId, collapse = ", "), "; drug exposure: ",
      paste(drugDatabaseId, collapse = ", "), "). Only results of the same ",
      "database can be merged."
    )
  }

  specifications <- CohortDiagnostics::getResultsDataModelSpecifications()

  # --------------------------------------------------------------------------
  # 3. Baseline covariates take precedence over drug-exposure covariates
  #    Drop, from all three covariate tables of the drug-exposure results,
  #    every covariate that the baseline results already define.
  # --------------------------------------------------------------------------
  covariateTables <- c("temporal_covariate_ref",
                       "temporal_covariate_value",
                       "temporal_covariate_value_dist")
  drugRows <- vapply(drug, nrow, integer(1))   # before any rows are dropped

  baselineCovariateIds <- baseline[["temporal_covariate_ref"]]$covariate_id
  skippedCovariates    <- intersect(drug[["temporal_covariate_ref"]]$covariate_id,
                                    baselineCovariateIds)
  for (tableName in covariateTables) {
    if (!is.null(drug[[tableName]])) {
      collides <- drug[[tableName]]$covariate_id %in% baselineCovariateIds
      drug[[tableName]] <- drug[[tableName]][!collides, , drop = FALSE]
    }
  }

  if (length(skippedCovariates) > 0) {
    ParallelLogger::logWarn(
      length(skippedCovariates), " covariate(s) exist in both the baseline and the ",
      "drug-exposure results. The baseline covariates were kept and the ",
      "drug-exposure versions were skipped (covariate_id: ",
      paste(skippedCovariates[seq_len(min(10, length(skippedCovariates)))], collapse = ", "),
      if (length(skippedCovariates) > 10) ", ..." else "", ")."
    )
  }

  # --------------------------------------------------------------------------
  # 4. Combine table by table, baseline rows first and winning on a key clash
  # --------------------------------------------------------------------------
  tableNames <- union(names(baseline), names(drug))
  merged     <- list()
  summary    <- list()

  for (tableName in tableNames) {
    primaryKey <- specifications$columnName[specifications$tableName == tableName &
                                              tolower(specifications$primaryKey) == "yes"]
    result <- mergeTable(
      tableName  = tableName,
      baseline   = baseline[[tableName]],
      drug       = drug[[tableName]],
      primaryKey = primaryKey
    )
    merged[[tableName]] <- result$data

    drugExposureRows <- if (tableName %in% names(drugRows)) drugRows[[tableName]] else 0L
    summary[[tableName]] <- data.frame(
      table                   = tableName,
      baselineRows            = if (is.null(baseline[[tableName]])) 0L else nrow(baseline[[tableName]]),
      drugExposureRows        = drugExposureRows,
      mergedRows              = nrow(result$data),
      drugExposureRowsAdded   = result$added,
      drugExposureRowsSkipped = drugExposureRows - result$added,
      stringsAsFactors = FALSE
    )
  }
  summary <- do.call(rbind, unname(summary))
  rownames(summary) <- NULL

  # --------------------------------------------------------------------------
  # 5. Consistency checks on the combined result
  # --------------------------------------------------------------------------
  checkMergedConsistency(merged)

  # --------------------------------------------------------------------------
  # 6. Write the merged zip
  # --------------------------------------------------------------------------
  writeResultsZip(merged, mergedZip)

  otherZips <- setdiff(
    normalizePath(list.files(outputFolder, pattern = "\\.zip$", recursive = TRUE, full.names = TRUE)),
    mergedZip
  )
  if (length(otherZips) > 0) {
    ParallelLogger::logWarn(
      "outputFolder also contains other zip file(s). ",
      "CohortDiagnostics::createMergedResultsFile() loads every zip in the folder it is ",
      "given, and a second zip for the same database replaces the merged results. ",
      "Use a folder that only holds the merged zip."
    )
  }

  ParallelLogger::logInfo("Merged diagnostics results written to ", mergedZip)
  invisible(list(zipFile = mergedZip, summary = summary))
}

# ------------------------------------------------------------------------------
# Internal helpers (not exported)
# ------------------------------------------------------------------------------

# Resolve a Results zip from either a zip path or a folder holding exactly one
findResultsZip <- function(path, argumentName) {
  if (length(path) != 1 || !file.exists(path)) {
    stop(argumentName, " does not exist: ", paste(path, collapse = ", "))
  }
  if (dir.exists(path)) {
    zips <- list.files(path, pattern = "^Results_.*\\.zip$", full.names = TRUE)
    if (length(zips) != 1) {
      stop(
        argumentName, ": expected exactly one Results_*.zip in ", path, " but found ",
        length(zips), ". Pass the path to the zip file instead."
      )
    }
    return(zips)
  }
  if (!grepl("\\.zip$", path, ignore.case = TRUE)) {
    stop(argumentName, " must be a .zip file or a folder containing one: ", path)
  }
  path
}

# Read all CSV files of a Results zip into a named list of data frames, keyed by
# table name (file name without .csv). Every cell is kept as the exact text
# found in the file: no type guessing, no whitespace trimming, and the literal
# text "NA" is not turned into a missing value (only empty fields are).
readResultsZip <- function(zipFile) {
  unzipFolder <- tempfile("diagnosticsResults")
  dir.create(unzipFolder)
  on.exit(unlink(unzipFolder, recursive = TRUE), add = TRUE)
  zip::unzip(zipFile, exdir = unzipFolder)

  files  <- list.files(unzipFolder, pattern = "\\.csv$", full.names = TRUE)
  tables <- lapply(files, function(file) {
    if (file.size(file) == 0) {
      return(NULL)
    }
    as.data.frame(
      readr::read_csv(
        file,
        col_types = readr::cols(.default = readr::col_character()),
        na        = "",
        trim_ws   = FALSE,
        progress  = FALSE
      ),
      stringsAsFactors = FALSE
    )
  })
  names(tables) <- sub("\\.csv$", "", basename(files))
  tables[!vapply(tables, is.null, logical(1))]
}

# Write a named list of data frames as CSV files into a zip. Missing values are
# written as empty fields.
writeResultsZip <- function(tables, zipFile) {
  csvFolder <- tempfile("mergedDiagnosticsResults")
  dir.create(csvFolder)
  on.exit(unlink(csvFolder, recursive = TRUE), add = TRUE)

  for (tableName in names(tables)) {
    readr::write_csv(tables[[tableName]],
                     file.path(csvFolder, paste0(tableName, ".csv")),
                     na = "")
  }

  if (file.exists(zipFile)) {
    unlink(zipFile)
  }
  zip::zip(zipfile = zipFile,
           files   = list.files(csvFolder),
           root    = csvFolder,
           mode    = "cherry-pick")
}

# One string per row identifying it by the given columns
rowKeys <- function(data, columns) {
  do.call(paste, c(unname(as.list(data[columns])), sep = "\r"))
}

# Combine one table of the two result sets. Rows of the baseline are kept as
# they are; rows of the drug-exposure results are added unless the baseline
# already has the same primary key. Tables outside the CohortDiagnostics data
# model (such as executionTimes.csv) have no primary key and are combined on the
# whole row.
mergeTable <- function(tableName, baseline, drug, primaryKey) {
  if (is.null(drug)) {
    return(list(data = baseline, added = 0L))
  }
  if (is.null(baseline)) {
    return(list(data = drug, added = nrow(drug)))
  }

  if (!setequal(names(baseline), names(drug))) {
    stop(
      "Table ", tableName, " has different columns in the two zips. Were they ",
      "created with the same version of CohortDiagnostics?"
    )
  }
  drug <- drug[, names(baseline), drop = FALSE]

  if (length(primaryKey) == 0 || !all(primaryKey %in% names(baseline))) {
    primaryKey <- names(baseline)
  }

  baselineKeys <- rowKeys(baseline, primaryKey)
  drugKeys     <- rowKeys(drug, primaryKey)
  clash        <- drugKeys %in% baselineKeys

  if (any(clash)) {
    # Same key in both: harmless if the whole row is identical, otherwise the
    # baseline version is kept and the difference is reported.
    differing <- clash & !(rowKeys(drug, names(drug)) %in% rowKeys(baseline, names(baseline)))
    if (any(differing)) {
      if (tableName == "temporal_time_ref") {
        stop(
          sum(differing), " time_id(s) of temporal_time_ref refer to different temporal ",
          "windows in the two zips. Both runs must use the same temporal windows."
        )
      }
      exampleKey <- gsub("\r", "/", drugKeys[differing][1])
      ParallelLogger::logWarn(
        sum(differing), " row(s) of table ", tableName, " have the same key in both ",
        "zips but different values (e.g. key ", exampleKey, "). The baseline values ",
        "were kept."
      )
    }
  }

  data <- rbind(baseline, drug[!clash, , drop = FALSE])

  if (tableName == "temporal_time_ref" &&
      anyDuplicated(paste(data$start_day, data$end_day)) > 0) {
    stop(
      "temporal_time_ref lists the same temporal window under different time_ids ",
      "in the two zips. Both runs must use the same temporal windows."
    )
  }

  list(data = data, added = sum(!clash))
}

# Make sure the merged covariate tables still reference each other correctly.
# CohortDiagnostics gives covariates that have no temporal window (demographics,
# Charlson index, distinct ingredient count, ...) the time_id -1 in
# temporal_covariate_value and 0 in temporal_covariate_value_dist. Those ids are
# deliberately absent from temporal_time_ref and are not treated as missing.
checkMergedConsistency <- function(merged) {
  check <- function(child, childColumn, parent, parentColumn, ignore = character()) {
    if (is.null(merged[[child]]) || is.null(merged[[parent]])) {
      return(invisible(NULL))
    }
    missing <- setdiff(unique(merged[[child]][[childColumn]]), merged[[parent]][[parentColumn]])
    missing <- setdiff(missing[!is.na(missing)], ignore)
    if (length(missing) > 0) {
      stop(
        "Merged results are inconsistent: ", child, " refers to ", parentColumn,
        " value(s) not found in ", parent, ": ",
        paste(missing[seq_len(min(5, length(missing)))], collapse = ", ")
      )
    }
  }
  noTimeWindow <- c("-1", "0")
  check("temporal_covariate_ref",        "analysis_id",  "temporal_analysis_ref",  "analysis_id")
  check("temporal_covariate_value",      "covariate_id", "temporal_covariate_ref", "covariate_id")
  check("temporal_covariate_value_dist", "covariate_id", "temporal_covariate_ref", "covariate_id")
  check("temporal_covariate_value",      "time_id",      "temporal_time_ref",      "time_id", noTimeWindow)
  check("temporal_covariate_value_dist", "time_id",      "temporal_time_ref",      "time_id", noTimeWindow)
}
