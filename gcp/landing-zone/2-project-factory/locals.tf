locals {
  group_members = {
    for key, name in var.groups : key => "group:${name}@${var.domain}"
  }

  projects = {
    dev-gke = {
      folder          = "platform/dev"
      project_id      = "${var.prefix}-dev-gke-0"
      shared_vpc_host = "dev"

      enable_container_repository = true

      services   = ["artifactregistry.googleapis.com", "compute.googleapis.com", "container.googleapis.com", "iam.googleapis.com", "logging.googleapis.com"]
      subnets    = ["us-east1/dev-default"]
      tag_values = ["firewall/http-server"]

      automation_roles = {
        rw = [
          "roles/compute.viewer",
          "roles/container.clusterAdmin",
        ]
        ro = [
          "roles/compute.viewer",
          "roles/container.clusterViewer",
        ]
      }

      group_roles = {
        developers = [
          "roles/container.viewer",
          "roles/logging.viewer",
        ]
      }

      service_accounts = {
        gke-node = {
          roles            = ["roles/container.defaultNodeServiceAccount"]
          repository_roles = ["roles/artifactregistry.reader"]
          user_groups      = []
        }
      }
    }

    dev-web = {
      folder          = "platform/dev"
      project_id      = "${var.prefix}-dev-web-0"
      shared_vpc_host = "dev"

      enable_container_repository = false

      services   = ["compute.googleapis.com", "iam.googleapis.com"]
      subnets    = ["us-east1/dev-default"]
      tag_values = ["firewall/http-server"]

      automation_roles = {
        rw = [
          "roles/compute.instanceAdmin.v1",
          "roles/compute.loadBalancerAdmin",
        ]
        ro = [
          "roles/compute.viewer",
        ]
      }

      group_roles = {
        developers = [
          "roles/compute.osLogin",
          "roles/iap.tunnelResourceAccessor",
        ]
      }

      service_accounts = {
        web-vm = {
          roles            = []
          repository_roles = []
          user_groups      = ["developers"]
        }
      }
    }
  }

  container_repository_projects = toset([
    for key, project in local.projects : key if project.enable_container_repository
  ])

  gke_projects = toset([
    for key, project in local.projects : key if contains(project.services, "container.googleapis.com")
  ])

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
}
