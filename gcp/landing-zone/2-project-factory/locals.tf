locals {
  projects = {
    dev-web = {
      folder          = "platform/dev"
      project_id      = "${var.prefix}-dev-web-0"
      shared_vpc_host = "dev"
      services        = ["compute.googleapis.com", "iam.googleapis.com"]
      subnets         = ["us-east1/dev-default"]
      tag_values      = ["firewall/http-server"]

      group_roles = {
        developers = [
          "roles/compute.osLogin",
          "roles/iap.tunnelResourceAccessor",
        ]
      }

      service_accounts = {
        web-vm = {
          user_groups = ["developers"]
        }
      }
    }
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
