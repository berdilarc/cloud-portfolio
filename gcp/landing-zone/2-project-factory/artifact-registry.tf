resource "google_artifact_registry_repository" "container" {
  for_each = {
    for key, project in local.projects : key => project if project.enable_container_repository
  }

  project       = google_project.workload[each.key].project_id
  location      = var.region
  repository_id = "containers"
  description   = "Container images of the ${each.value.project_id} project's workloads."
  format        = "DOCKER"

  docker_config {
    immutable_tags = true
  }

  depends_on = [time_sleep.workload]
}
