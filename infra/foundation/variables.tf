variable "name" {
  description = "Prefix for every resource. Lowercase, short."
  type        = string
  default     = "nauka"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.name))
    error_message = "Use 3-21 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "region" {
  description = "AWS region of every layer."
  type        = string
  default     = "ap-south-1"
}

variable "github_owner" {
  description = "GitHub user or organisation that owns the repository."
  type        = string
}

variable "github_repo" {
  description = "Repository name, without the owner."
  type        = string
}

variable "gitlab_project_path" {
  description = "group/project on gitlab.com. Leave empty to skip GitLab access."
  type        = string
  default     = ""
}

variable "domain" {
  description = "A domain with an existing Route 53 public hosted zone. Leave empty to work through port-forwarding."
  type        = string
  default     = ""
}

variable "budget_email" {
  description = "Receives AWS budget alerts."
  type        = string
}

variable "budget_usd" {
  description = "Monthly budget. Alerts at 50%, 80% and 100%. An alert does not stop spending."
  type        = number
  default     = 50
}
