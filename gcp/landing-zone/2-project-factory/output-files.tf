locals {
  provider_files = {
    for id, sa in local.automation_service_accounts : (sa.mode == "rw" ? local.automation_names[sa.project] : id) => {
      bucket          = google_storage_bucket.state[sa.project].name
      service_account = google_service_account.automation[id].email
    }
  }

  tfvars = {
    for key, project in local.projects : local.automation_names[key] => {
      network_id = var.network_ids[project.shared_vpc_host]
      project_id = google_project.workload[key].project_id
      resource_manager_tags = {
        for tag_value in project.tag_values : var.tag_keys[split("/", tag_value)[0]] => var.tag_values[tag_value]
      }
      service_accounts = {
        for name in keys(project.service_accounts) : name => google_service_account.workload["${key} ${name}"].email
      }
      subnet_ids = {
        for subnet in project.subnets : subnet => var.subnet_ids[project.shared_vpc_host][subnet]
      }
    }
  }
}

resource "google_storage_bucket_object" "providers" {
  for_each = local.provider_files

  name    = "providers/${each.key}-providers.tf"
  bucket  = google_storage_bucket.outputs.name
  content = templatefile("${path.module}/templates/providers.tftpl", each.value)
}

resource "google_storage_bucket_object" "tfvars" {
  for_each = local.tfvars

  name    = "tfvars/${each.key}.auto.tfvars.json"
  bucket  = google_storage_bucket.outputs.name
  content = jsonencode(each.value)
}
