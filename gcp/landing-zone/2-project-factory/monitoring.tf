locals {
  monitoring_project_id = "${var.prefix}-dev-monitoring-0"
}

resource "google_project" "monitoring" {
  name            = local.monitoring_project_id
  project_id      = local.monitoring_project_id
  folder_id       = google_folder.team_environment["platform/dev"].name
  billing_account = var.billing_account
}

resource "google_project_service" "monitoring" {
  project            = google_project.monitoring.project_id
  service            = "monitoring.googleapis.com"
  disable_on_destroy = false
}

resource "time_sleep" "monitoring" {
  create_duration = "120s"

  triggers = {
    services = google_project_service.monitoring.service
  }
}

resource "google_monitoring_monitored_project" "workload" {
  for_each = local.projects

  metrics_scope = google_project.monitoring.project_id
  name          = google_project.workload[each.key].project_id

  depends_on = [time_sleep.monitoring]
}
