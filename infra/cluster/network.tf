# The private network the cluster will live in. Everything here is free.

data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  vpc_cidr = "10.40.0.0/16"
  azs      = slice(data.aws_availability_zones.available.names, 0, 3)

  # One of each per zone. Pods take addresses from the private ones, so they are large.
  private_subnets = [for i in range(3) : cidrsubnet(local.vpc_cidr, 3, i)]
  public_subnets  = [for i in range(3) : cidrsubnet(local.vpc_cidr, 8, 240 + i)]
}

module "vpc" {
  # Version 6.9.0, pinned to its commit because a tag can be moved.
  source = "git::https://github.com/terraform-aws-modules/terraform-aws-vpc.git?ref=de96717ffa9ef9315ea14687055c0d53f85db5c6"

  name            = var.name
  cidr            = local.vpc_cidr
  azs             = local.azs
  private_subnets = local.private_subnets
  public_subnets  = local.public_subnets

  # Private subnets cannot reach the internet yet. The NAT gateway is billed by
  # the hour, so it arrives together with the cluster that needs it.
  enable_nat_gateway = false

  # Load balancers and Karpenter find their subnets by these tags.
  public_subnet_tags = { "kubernetes.io/role/elb" = 1 }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
    "karpenter.sh/discovery"          = var.name
  }
}

# A free private route to S3 and DynamoDB, which avoids NAT data charges later.
resource "aws_vpc_endpoint" "gateway" {
  for_each          = toset(["s3", "dynamodb"])
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.private_route_table_ids
}
