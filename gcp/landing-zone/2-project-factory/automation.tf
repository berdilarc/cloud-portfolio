locals {
  automation_project_id = "${var.prefix}-prod-teams-iac-0"

  automation_project_services = toset([
    "iam.googleapis.com",
  ])

  automation_modes = {
    rw = {
      access  = "read-write"
      command = "apply"
    }
    ro = {
      access  = "read-only"
      command = "plan"
    }
  }

  automation_service_accounts = {
    for sa in flatten([
      for key, project in local.projects : [
        for mode, mode_config in local.automation_modes : {
          id           = "${trimprefix(project.project_id, "${var.prefix}-")}-${mode}"
          display_name = "IaC ${key} (${mode_config.access})"
          description  = "Runs terraform ${mode_config.command} for the ${project.project_id} project."
        }
      ]
    ]) : sa.id => sa
  }
}

resource "google_project" "automation" {
  name            = local.automation_project_id
  project_id      = local.automation_project_id
  folder_id       = var.folder_ids["teams"]
  billing_account = var.billing_account
}

resource "google_project_service" "automation" {
  for_each = local.automation_project_services

  project            = google_project.automation.project_id
  service            = each.key
  disable_on_destroy = false
}

resource "google_service_account" "automation" {
  for_each = local.automation_service_accounts

  project      = google_project.automation.project_id
  account_id   = each.key
  display_name = each.value.display_name
  description  = each.value.description

  depends_on = [google_project_service.automation]
}
