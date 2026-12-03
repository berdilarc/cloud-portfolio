locals {
  workload_identity_pool = split("/providers/", var.workload_identity_provider)[0]

  github_subject_prefix = format(
    "repo:%s@%s/%s@%s",
    split("/", var.github_repository)[0],
    var.github_repository_owner_id,
    split("/", var.github_repository)[1],
    var.github_repository_id,
  )

  cicd_modes = {
    pr = {
      purpose         = "pull request plan"
      plans_role      = null
      automation_mode = "ro"
      trigger         = "on pull requests"
    }
    merge = {
      purpose         = "merge plan"
      plans_role      = "roles/storage.objectCreator"
      automation_mode = "ro"
      trigger         = "on merges to main"
    }
    apply = {
      purpose         = "apply"
      plans_role      = "roles/storage.objectViewer"
      automation_mode = "rw"
      trigger         = "after environment approval"
    }
  }

  cicd_service_accounts = {
    for sa in flatten([
      for key, project in local.projects : [
        for mode, mode_config in local.cicd_modes : {
          id                 = "${local.automation_names[key]}-cicd-${mode}"
          project            = key
          mode               = mode
          automation_account = "${local.automation_names[key]}-${mode_config.automation_mode}"
          display_name       = "IaC ${key} CI/CD (${mode_config.purpose})"
          description        = "Runs terraform ${local.automation_modes[mode_config.automation_mode].command} for the ${project.project_id} project ${mode_config.trigger}, as ${local.automation_names[key]}-${mode_config.automation_mode}."
          subject = {
            pr    = "${local.github_subject_prefix}:pull_request"
            merge = "${local.github_subject_prefix}:ref:refs/heads/main"
            apply = "${local.github_subject_prefix}:environment:${local.automation_names[key]}"
          }[mode]
        }
      ]
    ]) : sa.id => sa
  }
}

resource "google_service_account" "cicd" {
  for_each = local.cicd_service_accounts

  project      = google_project.automation.project_id
  account_id   = each.key
  display_name = each.value.display_name
  description  = each.value.description

  depends_on = [time_sleep.automation]
}

resource "google_service_account_iam_member" "cicd_workload_identity" {
  for_each = local.cicd_service_accounts

  service_account_id = google_service_account.cicd[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${local.workload_identity_pool}/subject/${each.value.subject}"
}

resource "google_service_account" "cicd_image" {
  for_each = local.container_repository_projects

  project      = google_project.automation.project_id
  account_id   = "${local.automation_names[each.key]}-cicd-image"
  display_name = "${each.key} CI/CD (image push)"
  description  = "Pushes the container images of the ${local.projects[each.key].project_id} project on merges to main."

  depends_on = [time_sleep.automation]
}

resource "google_service_account_iam_member" "cicd_image_workload_identity" {
  for_each = local.container_repository_projects

  service_account_id = google_service_account.cicd_image[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${local.workload_identity_pool}/subject/${local.github_subject_prefix}:ref:refs/heads/main"
}

resource "google_service_account" "cicd_deploy" {
  for_each = local.gke_projects

  project      = google_project.automation.project_id
  account_id   = "${local.automation_names[each.key]}-cicd-deploy"
  display_name = "${each.key} CI/CD (deploy)"
  description  = "Deploys the Kubernetes manifests to the GKE clusters of the ${local.projects[each.key].project_id} project after approval in the ${local.automation_names[each.key]} environment."

  depends_on = [time_sleep.automation]
}

resource "google_service_account_iam_member" "cicd_deploy_workload_identity" {
  for_each = local.gke_projects

  service_account_id = google_service_account.cicd_deploy[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${local.workload_identity_pool}/subject/${local.github_subject_prefix}:environment:${local.automation_names[each.key]}"
}

resource "google_storage_bucket" "cicd_plans" {
  name                        = "${google_project.automation.project_id}-cicd-plans"
  project                     = google_project.automation.project_id
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = false
  }

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  lifecycle_rule {
    condition {
      age = 7
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [time_sleep.automation]
}

resource "google_storage_managed_folder" "cicd_plans" {
  for_each = local.projects

  bucket        = google_storage_bucket.cicd_plans.name
  name          = "${local.automation_names[each.key]}/"
  force_destroy = true
}

resource "google_storage_managed_folder_iam_member" "cicd_plans" {
  for_each = {
    for id, sa in local.cicd_service_accounts : id => sa if local.cicd_modes[sa.mode].plans_role != null
  }

  bucket         = google_storage_managed_folder.cicd_plans[each.value.project].bucket
  managed_folder = google_storage_managed_folder.cicd_plans[each.value.project].name
  role           = local.cicd_modes[each.value.mode].plans_role
  member         = google_service_account.cicd[each.key].member
}

resource "google_storage_bucket_iam_member" "cicd_outputs" {
  for_each = local.cicd_service_accounts

  bucket = google_storage_bucket.outputs.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.cicd[each.key].member
}

resource "google_service_account_iam_member" "cicd_impersonation" {
  for_each = local.cicd_service_accounts

  service_account_id = google_service_account.automation[each.value.automation_account].name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = google_service_account.cicd[each.key].member
}

resource "google_artifact_registry_repository_iam_member" "cicd_image" {
  for_each = local.container_repository_projects

  project    = google_artifact_registry_repository.container[each.key].project
  location   = google_artifact_registry_repository.container[each.key].location
  repository = google_artifact_registry_repository.container[each.key].name
  role       = "roles/artifactregistry.writer"
  member     = google_service_account.cicd_image[each.key].member
}

resource "google_project_iam_member" "cicd_deploy" {
  for_each = local.gke_projects

  project = google_project.workload[each.key].project_id
  role    = "roles/container.developer"
  member  = google_service_account.cicd_deploy[each.key].member
}
