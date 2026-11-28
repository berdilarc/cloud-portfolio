locals {
  tfvars = {
    host_project_ids = { for key, project in google_project.host : key => project.project_id }
    subnet_ids = {
      for key, subnet in google_compute_subnetwork.default : key => {
        "${subnet.region}/${subnet.name}" = subnet.id
      }
    }
  }
}

resource "google_storage_bucket_object" "tfvars" {
  name    = "tfvars/2-networking.auto.tfvars.json"
  bucket  = var.storage_buckets["outputs"]
  content = jsonencode(local.tfvars)
}
