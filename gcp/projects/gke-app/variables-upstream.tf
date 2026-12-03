variable "network_id" {
  type        = string
  description = "Shared VPC network ID, as projects/<project>/global/networks/<name>. Set by the dev-gke-0 tfvars file."
}

variable "project_id" {
  type        = string
  description = "ID of the workload project. Set by the dev-gke-0 tfvars file."
}

variable "resource_manager_tags" {
  type        = map(string)
  description = "Secure Tags for the nodes, as tagKeys/<number> to tagValues/<number>. Set by the dev-gke-0 tfvars file."
}

variable "service_accounts" {
  type        = map(string)
  description = "Workload service account emails, keyed by account ID, such as gke-node. Set by the dev-gke-0 tfvars file."
}

variable "subnet_ids" {
  type        = map(string)
  description = "Shared VPC subnet IDs, as projects/<project>/regions/<region>/subnetworks/<name>, keyed by <region>/<name>, such as us-east1/dev-default. Set by the dev-gke-0 tfvars file."
}
