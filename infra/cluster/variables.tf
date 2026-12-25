variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "state_bucket" {
  description = "Bucket holding the foundation layer's state."
  type        = string
}

variable "kubernetes_version" {
  type    = string
  default = "1.36"
}

variable "system_instance_types" {
  description = "Several types, so Spot has somewhere to go. All 2 vCPU / 8 GiB, x86."
  type        = list(string)
  default     = ["t3.large", "t3a.large", "m6i.large", "m6a.large"]
}

variable "system_capacity_type" {
  type    = string
  default = "SPOT"
}

variable "admin_principal_arns" {
  description = "Your own IAM user or role ARN, so kubectl works from your laptop."
  type        = list(string)
  default     = []
}

variable "api_allowed_cidrs" {
  description = "Who can reach the Kubernetes API endpoint. GitHub-hosted runners have no fixed IP, so it is open by default and protected by IAM."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "git_revision" {
  description = "Branch Argo CD follows."
  type        = string
  default     = "main"
}
