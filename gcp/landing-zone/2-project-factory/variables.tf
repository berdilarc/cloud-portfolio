variable "prefix" {
  type        = string
  description = "Short string that starts every globally unique name, such as project IDs."

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.prefix))
    error_message = "The prefix must be 2 to 8 lowercase letters or digits and start with a letter."
  }
}

variable "billing_account" {
  type        = string
  description = "ID of the billing account linked to every project, as XXXXXX-XXXXXX-XXXXXX."
}

variable "domain" {
  type        = string
  description = "Domain of the organization and its Cloud Identity groups."
}

variable "region" {
  type        = string
  description = "Region for regional resources, such as the state buckets."
}

variable "github_repository_id" {
  type        = string
  description = "Numeric ID of the GitHub repository. Only tokens issued to this repository are accepted."
}

variable "github_repository_owner_id" {
  type        = string
  description = "Numeric ID of the GitHub user or organization that owns the repository."
}

variable "github_repository" {
  type        = string
  description = "GitHub repository that runs the CI workflows, as owner/name."
}

variable "groups" {
  type = object({
    developers    = string
    iac_operators = string
  })
  description = "Names of the Cloud Identity groups that get roles from this stage, without the domain: developers sign in to the workload projects' VMs, and iac_operators run local plans for them."
}
