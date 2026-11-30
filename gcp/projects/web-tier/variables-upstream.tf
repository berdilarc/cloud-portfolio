variable "project_id" {
  type        = string
  description = "ID of the workload project. Set by the dev-web-0 tfvars file."
}

variable "resource_manager_tags" {
  type        = map(string)
  description = "Secure Tags for the VMs, as tagKeys/<number> to tagValues/<number>. Set by the dev-web-0 tfvars file."
}

variable "service_accounts" {
  type        = map(string)
  description = "Workload service account emails, keyed by account ID, such as web-vm. Set by the dev-web-0 tfvars file."
}

variable "subnet_ids" {
  type        = map(string)
  description = "Shared VPC subnet IDs, as projects/<project>/regions/<region>/subnetworks/<name>, keyed by <region>/<name>, such as us-east1/dev-default. Set by the dev-web-0 tfvars file."
}
