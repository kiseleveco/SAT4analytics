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
