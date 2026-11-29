locals {
  group_members = {
    for key, name in var.groups : key => "group:${name}@${var.domain}"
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

  project_tag_values = {
    for pair in flatten([
      for key, project in local.projects : [
        for tag_value in project.tag_values : {
          project   = key
          tag_value = tag_value
        }
      ]
    ]) : "${pair.project} ${pair.tag_value}" => pair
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

  project_service_accounts = {
    for account in flatten([
      for key, project in local.projects : [
        for name, service_account in project.service_accounts : {
          project = key
          name    = name
        }
      ]
    ]) : "${account.project} ${account.name}" => account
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

resource "google_project_iam_member" "group" {
  for_each = local.project_group_bindings

  project = google_project.workload[each.value.project].project_id
  role    = each.value.role
  member  = local.group_members[each.value.group]
}

resource "google_service_account" "workload" {
  for_each = local.project_service_accounts

  project      = google_project.workload[each.value.project].project_id
  account_id   = each.value.name
  display_name = "Workload ${each.value.name}"
  description  = "Workload service account of the ${local.projects[each.value.project].project_id} project."

  depends_on = [google_project_service.workload]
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

  depends_on = [google_project_service.workload]
}

# Managed instance groups create their VMs as the Google APIs service agent.
resource "google_compute_subnetwork_iam_member" "service_agent" {
  for_each = local.project_subnets

  subnetwork = var.subnet_ids[local.projects[each.value.project].shared_vpc_host][each.value.subnet]
  role       = "roles/compute.networkUser"
  member     = "serviceAccount:${google_project.workload[each.value.project].number}@cloudservices.gserviceaccount.com"
}

# Managed instance groups bind tags to their VMs as the caller and then as
# the Google APIs service agent.
resource "google_tags_tag_value_iam_member" "automation" {
  for_each = local.project_tag_values

  tag_value = var.tag_values[each.value.tag_value]
  role      = "roles/resourcemanager.tagUser"
  member    = google_service_account.automation["${local.automation_names[each.value.project]}-rw"].member
}

resource "google_tags_tag_value_iam_member" "service_agent" {
  for_each = local.project_tag_values

  tag_value = var.tag_values[each.value.tag_value]
  role      = "roles/resourcemanager.tagUser"
  member    = "serviceAccount:${google_project.workload[each.value.project].number}@cloudservices.gserviceaccount.com"
}
