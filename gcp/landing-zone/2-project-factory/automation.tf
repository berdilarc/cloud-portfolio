locals {
  automation_project_id = "${var.prefix}-prod-teams-iac-0"

  automation_project_services = toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "storage.googleapis.com",
  ])

  automation_names = {
    for key, project in local.projects : key => trimprefix(project.project_id, "${var.prefix}-")
  }

  automation_modes = {
    rw = {
      access      = "read-write"
      command     = "apply"
      object_role = "roles/storage.objectUser"
    }
    ro = {
      access      = "read-only"
      command     = "plan"
      object_role = "roles/storage.objectViewer"
    }
  }

  local_plan_members = {
    agent         = "serviceAccount:${var.service_accounts["iac-agent"]}"
    iac_operators = local.group_members.iac_operators
  }

  local_plan_bindings = {
    for pair in setproduct(keys(local.projects), keys(local.local_plan_members)) : "${local.automation_names[pair[0]]}-ro ${pair[1]}" => {
      service_account = "${local.automation_names[pair[0]]}-ro"
      member          = local.local_plan_members[pair[1]]
    }
  }

  project_automation_bindings = {
    for binding in flatten([
      for key, project in local.projects : [
        for mode, roles in project.automation_roles : [
          for role in roles : {
            project         = key
            service_account = "${local.automation_names[key]}-${mode}"
            role            = role
          }
        ]
      ]
    ]) : "${binding.service_account} ${binding.role}" => binding
  }

  automation_service_accounts = {
    for sa in flatten([
      for key, project in local.projects : [
        for mode, mode_config in local.automation_modes : {
          id           = "${local.automation_names[key]}-${mode}"
          project      = key
          mode         = mode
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

resource "time_sleep" "automation" {
  create_duration = "120s"

  triggers = {
    services = join(",", sort(local.automation_project_services))
  }

  depends_on = [google_project_service.automation]
}

resource "google_project_iam_member" "automation_storage_viewer" {
  project = google_project.automation.project_id
  role    = var.custom_roles["storage_viewer"]
  member  = "serviceAccount:${var.service_accounts["iac-pf-ro"]}"
}

resource "google_service_account" "automation" {
  for_each = local.automation_service_accounts

  project      = google_project.automation.project_id
  account_id   = each.key
  display_name = each.value.display_name
  description  = each.value.description

  depends_on = [time_sleep.automation]
}

resource "google_service_account_iam_member" "local_plan" {
  for_each = local.local_plan_bindings

  service_account_id = google_service_account.automation[each.value.service_account].name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = each.value.member
}

resource "google_storage_bucket" "state" {
  for_each = local.projects

  name                        = "${google_project.automation.project_id}-${local.automation_names[each.key]}-state"
  project                     = google_project.automation.project_id
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions         = 5
      days_since_noncurrent_time = 30
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [time_sleep.automation]
}

resource "google_storage_bucket_iam_member" "state" {
  for_each = local.automation_service_accounts

  bucket = google_storage_bucket.state[each.value.project].name
  role   = local.automation_modes[each.value.mode].object_role
  member = google_service_account.automation[each.key].member
}

resource "google_storage_bucket" "outputs" {
  name                        = "${google_project.automation.project_id}-outputs"
  project                     = google_project.automation.project_id
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions         = 5
      days_since_noncurrent_time = 30
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [time_sleep.automation]
}

resource "google_project_iam_member" "automation" {
  for_each = local.project_automation_bindings

  project = google_project.workload[each.value.project].project_id
  role    = each.value.role
  member  = google_service_account.automation[each.value.service_account].member
}

# Creating a VM or an instance group that runs as a service account
# requires Service Account User on it.
resource "google_service_account_iam_member" "automation" {
  for_each = local.project_service_accounts

  service_account_id = google_service_account.workload[each.key].name
  role               = "roles/iam.serviceAccountUser"
  member             = google_service_account.automation["${local.automation_names[each.value.project]}-rw"].member
}

resource "google_compute_subnetwork_iam_member" "automation" {
  for_each = local.project_subnets

  subnetwork = var.subnet_ids[local.projects[each.value.project].shared_vpc_host][each.value.subnet]
  role       = "roles/compute.networkUser"
  member     = google_service_account.automation["${local.automation_names[each.value.project]}-rw"].member
}

# Managed instance groups bind tags to their VMs as the caller and then as
# the Google APIs service agent.
resource "google_tags_tag_value_iam_member" "automation" {
  for_each = local.project_tag_values

  tag_value = var.tag_values[each.value.tag_value]
  role      = "roles/resourcemanager.tagUser"
  member    = google_service_account.automation["${local.automation_names[each.value.project]}-rw"].member
}
