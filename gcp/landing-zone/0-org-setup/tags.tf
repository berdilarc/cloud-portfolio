locals {
  firewall_key_roles = {
    "iac-pf-rw" = google_organization_iam_custom_role.stage["tag_key_iam_admin"].name
    "iac-pf-ro" = google_organization_iam_custom_role.stage["tag_viewer"].name
  }

  firewall_tag_roles = {
    "iac-networking-rw" = "roles/resourcemanager.tagUser"
    "iac-networking-ro" = "roles/resourcemanager.tagViewer"
    "iac-pf-rw"         = google_organization_iam_custom_role.stage["tag_value_iam_admin"].name
    "iac-pf-ro"         = google_organization_iam_custom_role.stage["tag_viewer"].name
  }
}

resource "google_tags_tag_key" "firewall" {
  description = "Secure Tags that select VMs as targets or sources of Cloud NGFW policy rules."
  parent      = local.org_name
  purpose     = "GCE_FIREWALL"
  short_name  = "firewall"
  purpose_data = {
    organization = "auto"
  }
}

resource "google_tags_tag_key_iam_member" "firewall" {
  for_each = local.firewall_key_roles

  tag_key = google_tags_tag_key.firewall.id
  role    = each.value
  member  = google_service_account.stage[each.key].member
}

resource "google_tags_tag_value" "firewall_http_server" {
  description = "VMs that serve HTTP and HTTPS behind a load balancer."
  parent      = google_tags_tag_key.firewall.id
  short_name  = "http-server"
}

resource "google_tags_tag_value_iam_member" "firewall_http_server" {
  for_each = local.firewall_tag_roles

  tag_value = google_tags_tag_value.firewall_http_server.id
  role      = each.value
  member    = google_service_account.stage[each.key].member
}
