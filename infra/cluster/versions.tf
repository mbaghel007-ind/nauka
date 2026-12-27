terraform {
  required_version = "~> 1.17.0"

  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.75" }
  }

  # The pipeline passes bucket and region.
  backend "s3" {
    key          = "cluster/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = var.name, ManagedBy = "terraform", Layer = "cluster" }
  }
}
