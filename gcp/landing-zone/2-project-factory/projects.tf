locals {
  gke_project_tag_keys = {
    for pair in distinct(flatten([
      for key in local.gke_projects : [
        for tag_value in local.projects[key].tag_values : {
          project = key
          tag_key = split("/", tag_value)[0]
        }
      ]
    ])) : "${pair.project} ${pair.tag_key}" => pair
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

  project_group_bindings = {
    for binding in flatten([
      for key, project in local.projects : [
        for group, roles in project.group_roles : [
          for role in roles : {
            project = key
            group   = group
            role    = role
          }
        ]
      ]
    ]) : "${binding.project} ${binding.group} ${binding.role}" => binding
  }

  service_account_group_users = {
    for user in flatten([
      for key, project in local.projects : [
        for name, service_account in project.service_accounts : [
          for group in service_account.user_groups : {
            service_account = "${key} ${name}"
            group           = group
          }
        ]
      ]
    ]) : "${user.service_account} ${user.group}" => user
  }

  service_account_repository_bindings = {
    for binding in flatten([
      for key, project in local.projects : [
        for name, service_account in project.service_accounts : [
          for role in service_account.repository_roles : {
            project         = key
            service_account = "${key} ${name}"
            role            = role
          }
        ]
      ]
    ]) : "${binding.service_account} ${binding.role}" => binding
  }

  service_account_project_bindings = {
    for binding in flatten([
      for key, project in local.projects : [
        for name, service_account in project.service_accounts : [
          for role in service_account.roles : {
            project         = key
            service_account = "${key} ${name}"
            role            = role
          }
        ]
      ]
    ]) : "${binding.service_account} ${binding.role}" => binding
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

# Enabled APIs take a while to work everywhere and to create their service
# agents.
resource "time_sleep" "workload" {
  for_each = local.projects

  create_duration = "120s"

  triggers = {
    services = join(",", sort(each.value.services))
  }

  depends_on = [google_project_service.workload]
}

resource "google_project_iam_member" "group" {
  for_each = local.project_group_bindings

  project = google_project.workload[each.value.project].project_id
  role    = each.value.role
  member  = local.group_members[each.value.group]
}

resource "google_project_iam_member" "service_account" {
  for_each = local.service_account_project_bindings

  project = google_project.workload[each.value.project].project_id
  role    = each.value.role
  member  = google_service_account.workload[each.value.service_account].member
}

resource "google_service_account" "workload" {
  for_each = local.project_service_accounts

  project      = google_project.workload[each.value.project].project_id
  account_id   = each.value.name
  display_name = "Workload ${each.value.name}"
  description  = "Workload service account of the ${local.projects[each.value.project].project_id} project."

  depends_on = [time_sleep.workload]
}

# OS Login requires Service Account User on the service account that a VM
# runs as.
resource "google_service_account_iam_member" "group" {
  for_each = local.service_account_group_users

  service_account_id = google_service_account.workload[each.value.service_account].name
  role               = "roles/iam.serviceAccountUser"
  member             = local.group_members[each.value.group]
}

resource "google_compute_shared_vpc_service_project" "workload" {
  for_each = local.projects

  host_project    = var.host_project_ids[each.value.shared_vpc_host]
  service_project = google_project.workload[each.key].project_id

  depends_on = [time_sleep.workload]
}

# Managed instance groups create their VMs as the Google APIs service agent.
resource "google_compute_subnetwork_iam_member" "service_agent" {
  for_each = local.project_subnets

  subnetwork = var.subnet_ids[local.projects[each.value.project].shared_vpc_host][each.value.subnet]
  role       = "roles/compute.networkUser"
  member     = "serviceAccount:${google_project.workload[each.value.project].number}@cloudservices.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

# GKE clusters in a Shared VPC use the host project's network as the GKE
# service agent of their own project.
resource "google_compute_subnetwork_iam_member" "gke_service_agent" {
  for_each = {
    for key, pair in local.project_subnets : key => pair if contains(local.gke_projects, pair.project)
  }

  subnetwork = var.subnet_ids[local.projects[each.value.project].shared_vpc_host][each.value.subnet]
  role       = "roles/compute.networkUser"
  member     = "serviceAccount:service-${google_project.workload[each.value.project].number}@container-engine-robot.iam.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

resource "google_project_iam_member" "gke_service_agent" {
  for_each = local.gke_projects

  project = var.host_project_ids[local.projects[each.key].shared_vpc_host]
  role    = "roles/container.hostServiceAgentUser"
  member  = "serviceAccount:service-${google_project.workload[each.key].number}@container-engine-robot.iam.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

# Managed instance groups bind tags to their VMs as the caller and then as
# the Google APIs service agent.
resource "google_tags_tag_value_iam_member" "service_agent" {
  for_each = local.project_tag_values

  tag_value = var.tag_values[each.value.tag_value]
  role      = "roles/resourcemanager.tagUser"
  member    = "serviceAccount:${google_project.workload[each.value.project].number}@cloudservices.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

# GKE binds tags to the nodes that it creates as the GKE service agent, and
# holds each tag value so that it can't be deleted while nodes use it.
resource "google_tags_tag_value_iam_member" "gke_service_agent" {
  for_each = {
    for key, pair in local.project_tag_values : key => pair if contains(local.gke_projects, pair.project)
  }

  tag_value = var.tag_values[each.value.tag_value]
  role      = "roles/resourcemanager.tagUser"
  member    = "serviceAccount:service-${google_project.workload[each.value.project].number}@container-engine-robot.iam.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

resource "google_tags_tag_value_iam_member" "gke_service_agent_hold" {
  for_each = {
    for key, pair in local.project_tag_values : key => pair if contains(local.gke_projects, pair.project)
  }

  tag_value = var.tag_values[each.value.tag_value]
  role      = "roles/resourcemanager.tagHoldAdmin"
  member    = "serviceAccount:service-${google_project.workload[each.value.project].number}@container-engine-robot.iam.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

# GKE reads the keys of the tags before it binds them to nodes. The GKE docs
# give both service agents access to the keys.
resource "google_tags_tag_key_iam_member" "gke_service_agent" {
  for_each = local.gke_project_tag_keys

  tag_key = var.tag_keys[each.value.tag_key]
  role    = "roles/resourcemanager.tagViewer"
  member  = "serviceAccount:service-${google_project.workload[each.value.project].number}@container-engine-robot.iam.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

resource "google_tags_tag_key_iam_member" "service_agent" {
  for_each = local.gke_project_tag_keys

  tag_key = var.tag_keys[each.value.tag_key]
  role    = "roles/resourcemanager.tagViewer"
  member  = "serviceAccount:${google_project.workload[each.value.project].number}@cloudservices.gserviceaccount.com"

  depends_on = [time_sleep.workload]
}

# GKE nodes pull images as the service account that they run as.
resource "google_artifact_registry_repository_iam_member" "service_account" {
  for_each = local.service_account_repository_bindings

  project    = google_artifact_registry_repository.container[each.value.project].project
  location   = google_artifact_registry_repository.container[each.value.project].location
  repository = google_artifact_registry_repository.container[each.value.project].name
  role       = each.value.role
  member     = google_service_account.workload[each.value.service_account].member
}
