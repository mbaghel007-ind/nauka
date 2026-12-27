# Runs offline: fake credentials, and the only AWS lookup is overridden.
provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_data {
  target = data.aws_availability_zones.available
  values = { names = ["ap-south-1a", "ap-south-1b", "ap-south-1c"] }
}

run "network_is_private_and_free" {
  command = plan

  assert {
    condition     = length(module.vpc.natgw_ids) == 0
    error_message = "A NAT gateway is billed by the hour. Add it with the cluster, not before."
  }

  assert {
    condition     = length(distinct(local.azs)) == 3 && length(local.private_subnets) == 3 && length(local.public_subnets) == 3
    error_message = "Use three zones, each with a private and a public subnet."
  }

  assert {
    condition     = alltrue([for e in aws_vpc_endpoint.gateway : e.vpc_endpoint_type == "Gateway"])
    error_message = "Only gateway endpoints are free. Interface endpoints are billed by the hour."
  }
}
