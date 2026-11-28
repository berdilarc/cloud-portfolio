variable "folder_ids" {
  type        = map(string)
  description = "Folder resource names, as folders/<number>, keyed by path, such as teams. Set by the 0-org-setup tfvars file."
}

variable "host_project_ids" {
  type        = map(string)
  description = "Shared VPC host project IDs, keyed by VPC, such as dev. Set by the 2-networking tfvars file."
}

variable "subnet_ids" {
  type        = map(map(string))
  description = "Subnet IDs, as projects/<project>/regions/<region>/subnetworks/<name>, keyed by VPC and then by <region>/<name>, such as dev and us-east1/dev-default. Set by the 2-networking tfvars file."
}
