# Authorized networks restrict IP-based endpoints, which are disabled; the
# DNS-based endpoint checks IAM instead.
#trivy:ignore:GCP-0061
resource "google_container_cluster" "apps" {
  name                = "apps"
  project             = var.project_id
  location            = var.region
  network             = var.network_id
  subnetwork          = var.subnet_ids["${var.region}/dev-default"]
  enable_autopilot    = true
  deletion_protection = false

  cluster_autoscaling {
    auto_provisioning_defaults {
      service_account = var.service_accounts["gke-node"]
    }
  }

  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }

    ip_endpoints_config {
      enabled = false
    }
  }

  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  node_pool_auto_config {
    resource_manager_tags = var.resource_manager_tags
  }

  private_cluster_config {
    enable_private_nodes = true
  }
}
