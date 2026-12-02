resource "google_artifact_registry_repository" "container" {
  for_each = local.container_repository_projects

  project       = google_project.workload[each.key].project_id
  location      = var.region
  repository_id = "containers"
  description   = "Container images of the ${local.projects[each.key].project_id} project's workloads."
  format        = "DOCKER"

  docker_config {
    immutable_tags = true
  }

  depends_on = [time_sleep.workload]
}
