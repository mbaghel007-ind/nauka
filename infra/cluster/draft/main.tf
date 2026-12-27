data "terraform_remote_state" "foundation" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "foundation/terraform.tfstate"
    region = var.region
  }
}

data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  p        = data.terraform_remote_state.foundation.outputs.platform
  azs      = slice(data.aws_availability_zones.available.names, 0, 3)
  vpc_cidr = "10.40.0.0/16"
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.9.0"

  name = local.p.name
  cidr = local.vpc_cidr
  azs  = local.azs

  private_subnets = [for i in range(3) : cidrsubnet(local.vpc_cidr, 3, i)]
  public_subnets  = [for i in range(3) : cidrsubnet(local.vpc_cidr, 8, 240 + i)]

  # One NAT gateway keeps the bill down. A real production VPC has one per zone.
  enable_nat_gateway = true
  single_nat_gateway = true

  public_subnet_tags = { "kubernetes.io/role/elb" = 1 }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
    "karpenter.sh/discovery"          = local.p.name
  }
}

# Free, and keeps image layers and telemetry off the NAT gateway's data charge.
resource "aws_vpc_endpoint" "gateway" {
  for_each          = toset(["s3", "dynamodb"])
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.private_route_table_ids
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.31.0"

  name               = local.p.name
  kubernetes_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  endpoint_public_access       = true
  endpoint_public_access_cidrs = var.api_allowed_cidrs

  # Fall out of support by upgrading, not by paying for extended support.
  upgrade_policy = { support_type = "STANDARD" }

  # Workloads use EKS Pod Identity, so no IRSA provider is needed.
  enable_irsa = false

  # EKS already envelope-encrypts Kubernetes data with an AWS-owned key.
  # A customer-managed key would be left "pending deletion" by every destroy.
  create_kms_key    = false
  encryption_config = null

  enabled_log_types                      = ["audit", "authenticator"]
  cloudwatch_log_group_retention_in_days = 3

  enable_cluster_creator_admin_permissions = true
  access_entries = {
    for i, arn in var.admin_principal_arns : "admin-${i}" => {
      principal_arn = arn
      policy_associations = {
        admin = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
  }

  addons = {
    vpc-cni = {
      before_compute = true
      configuration_values = jsonencode({
        env = { ENABLE_PREFIX_DELEGATION = "true", WARM_PREFIX_TARGET = "1" }
      })
    }
    eks-pod-identity-agent = { before_compute = true }
    kube-proxy             = {}
    coredns                = {}
    metrics-server         = {}
    aws-ebs-csi-driver = {
      pod_identity_association = [{
        role_arn        = module.pod_identity["ebs-csi"].iam_role_arn
        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  # Runs the platform itself. Karpenter adds nodes for everything else.
  eks_managed_node_groups = {
    system = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.system_instance_types
      capacity_type  = var.system_capacity_type
      min_size       = 2
      desired_size   = 2
      max_size       = 4
      labels         = { "platform/node-role" = "system" }

      # Prefix delegation gives enough IPs for 110 pods; kubelet must be told.
      cloudinit_pre_nodeadm = [{
        content_type = "application/node.eks.aws"
        content      = <<-YAML
          apiVersion: node.eks.aws/v1alpha1
          kind: NodeConfig
          spec:
            kubelet:
              config:
                maxPods: 110
        YAML
      }]

      block_device_mappings = {
        root = {
          device_name = "/dev/xvda"
          ebs         = { volume_size = 40, volume_type = "gp3", encrypted = true, delete_on_termination = true }
        }
      }
    }
  }

  node_security_group_additional_rules = {
    # The API server calls Istio's validation webhook on this port.
    ingress_istiod_webhook = {
      description                   = "Cluster API to istiod webhook"
      protocol                      = "tcp"
      from_port                     = 15017
      to_port                       = 15017
      type                          = "ingress"
      source_cluster_security_group = true
    }
  }
  node_security_group_tags = { "karpenter.sh/discovery" = local.p.name }
}

module "karpenter" {
  source  = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "21.31.0"

  cluster_name                  = module.eks.cluster_name
  namespace                     = "karpenter"
  service_account               = "karpenter"
  node_iam_role_name            = "${local.p.name}-karpenter-node"
  node_iam_role_use_name_prefix = false
}
