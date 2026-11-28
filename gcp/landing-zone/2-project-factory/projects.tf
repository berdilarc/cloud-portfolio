locals {
  projects = {
    dev-web = {
      folder          = "platform/dev"
      project_id      = "${var.prefix}-dev-web-0"
      shared_vpc_host = "dev"
      services        = ["compute.googleapis.com"]
      subnets         = ["us-east1/dev-default"]
    }
  }

  project_services = {
    for pair in flatten([
      for key, project in local.projects : [
        for service in project.services : {
          project = key
          service = service
        }
      ]
    ]) : "${pair.project} ${pair.service}" => pair
  }

  project_subnets = {
    for pair in flatten([
      for key, project in local.projects : [
        for subnet in project.subnets : {
          project = key
          subnet  = subnet
        }
      ]
    ]) : "${pair.project} ${pair.subnet}" => pair
  }
}

resource "google_project" "workload" {
  for_each = local.projects

  name            = each.value.project_id
  project_id      = each.value.project_id
  folder_id       = google_folder.team_environment[each.value.folder].name
  billing_account = var.billing_account
}

resource "google_project_service" "workload" {
  for_each = local.project_services

  project            = google_project.workload[each.value.project].project_id
  service            = each.value.service
  disable_on_destroy = false
}

resource "google_compute_shared_vpc_service_project" "workload" {
  for_each = local.projects

  host_project    = var.host_project_ids[each.value.shared_vpc_host]
  service_project = google_project.workload[each.key].project_id

  depends_on = [google_project_service.workload]
}

# Managed instance groups create their VMs as the Google APIs service agent.
resource "google_compute_subnetwork_iam_member" "service_agent" {
  for_each = local.project_subnets

  subnetwork = var.subnet_ids[local.projects[each.value.project].shared_vpc_host][each.value.subnet]
  role       = "roles/compute.networkUser"
  member     = "serviceAccount:${google_project.workload[each.value.project].number}@cloudservices.gserviceaccount.com"
}
