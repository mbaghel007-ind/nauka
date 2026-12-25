variable "name" {
  description = "Prefix for every resource. Must match the bootstrap stack."
  type        = string
  default     = "nauka"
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

variable "github_owner_id" {
  description = "Numeric owner ID. Part of the OIDC subject since 15 July 2026."
  type        = string
}

variable "github_repo_id" {
  description = "Numeric repository ID, for the same reason."
  type        = string
}

variable "gitlab_project_path" {
  description = "group/project on gitlab.com. Leave empty to skip GitLab access."
  type        = string
  default     = ""
}
