variable "folder_ids" {
  type        = map(string)
  description = "Folder resource names, as folders/<number>, keyed by path, such as teams. Set by the 0-org-setup tfvars file."
}

variable "host_project_ids" {
  type        = map(string)
  description = "Shared VPC host project IDs, keyed by VPC, such as dev. Set by the 2-networking tfvars file."
}

variable "network_ids" {
  type        = map(string)
  description = "VPC network IDs, as projects/<project>/global/networks/<name>, keyed by VPC, such as dev. Set by the 2-networking tfvars file."
}

variable "subnet_ids" {
  type        = map(map(string))
  description = "Subnet IDs, as projects/<project>/regions/<region>/subnetworks/<name>, keyed by VPC and then by <region>/<name>, such as dev and us-east1/dev-default. Set by the 2-networking tfvars file."
}

variable "custom_roles" {
  type        = map(string)
  description = "Custom role names, as organizations/<org_id>/roles/<role_id>, keyed by purpose, such as storage_viewer. Set by the 0-org-setup tfvars file."
}

variable "service_accounts" {
  type        = map(string)
  description = "Service account emails of the stages and of iac-agent, keyed by account ID, such as iac-pf-ro. Set by the 0-org-setup tfvars file."
}

variable "tag_keys" {
  type        = map(string)
  description = "Tag key resource names, as tagKeys/<number>, keyed by short name, such as firewall. Set by the 0-org-setup tfvars file."
}

variable "tag_values" {
  type        = map(string)
  description = "Tag value resource names, as tagValues/<number>, keyed by key/value, such as firewall/http-server. Set by the 0-org-setup tfvars file."
}

variable "workload_identity_provider" {
  type        = string
  description = "Workload identity provider resource name, as projects/<number>/locations/global/workloadIdentityPools/<pool>/providers/<provider>. Set by the 0-org-setup tfvars file."
}
