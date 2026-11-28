locals {
  automation_project_id = "${var.prefix}-prod-teams-iac-0"
}

resource "google_project" "automation" {
  name            = local.automation_project_id
  project_id      = local.automation_project_id
  folder_id       = var.folder_ids["teams"]
  billing_account = var.billing_account
}
