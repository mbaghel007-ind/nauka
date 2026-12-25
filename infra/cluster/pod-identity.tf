# One IAM role per workload, bound to one service account by EKS Pod Identity.

locals {
  telemetry_arn = "arn:aws:s3:::${local.p.telemetry_bucket}"

  s3_statements = [
    { actions = ["s3:ListBucket"], resources = [local.telemetry_arn] },
    { actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:GetObjectTagging", "s3:PutObjectTagging"], resources = ["${local.telemetry_arn}/*"] },
  ]

  controllers = {
    "ebs-csi"          = { namespace = "", service_account = "", statements = [] }
    "lb-controller"    = { namespace = "kube-system", service_account = "aws-load-balancer-controller", statements = [] }
    "external-secrets" = { namespace = "external-secrets", service_account = "external-secrets", statements = [] }
    "external-dns"     = { namespace = "external-dns", service_account = "external-dns", statements = [] }
    "loki"             = { namespace = "observability", service_account = "loki", statements = local.s3_statements }
    "tempo"            = { namespace = "observability", service_account = "tempo", statements = local.s3_statements }
    "keda" = {
      namespace       = "keda"
      service_account = "keda-operator"
      statements      = [{ actions = ["sqs:GetQueueAttributes"], resources = [for e in local.p.environments : e.orders_queue_arn] }]
    }
    "kyverno" = {
      namespace       = "kyverno"
      service_account = "kyverno-admission-controller"
      statements = [
        { actions = ["ecr:GetAuthorizationToken"], resources = ["*"] },
        { actions = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:DescribeImages"], resources = ["arn:aws:ecr:${var.region}:${local.p.account_id}:repository/${local.p.name}/*"] },
      ]
    }
    # Read-only prices for OpenCost.
    "opencost" = {
      namespace       = "opencost"
      service_account = "opencost"
      statements      = [{ actions = ["ec2:DescribeSpotPriceHistory", "ec2:DescribeAddresses", "ec2:DescribeVolumes", "pricing:GetProducts"], resources = ["*"] }]
    }
  }

  shop = merge([
    for env, e in local.p.environments : {
      "shop-${env}-orders" = {
        namespace       = "shop-${env}"
        service_account = "orders"
        statements = [
          { actions = ["dynamodb:PutItem", "dynamodb:GetItem", "dynamodb:Query"], resources = [e.orders_table_arn, "${e.orders_table_arn}/index/*"] },
          { actions = ["sqs:SendMessage"], resources = [e.orders_queue_arn] },
        ]
      }
      "shop-${env}-fulfilment" = {
        namespace       = "shop-${env}"
        service_account = "fulfilment"
        statements = [
          { actions = ["dynamodb:UpdateItem"], resources = [e.orders_table_arn] },
          { actions = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"], resources = [e.orders_queue_arn] },
        ]
      }
    }
  ]...)

  identities = {
    for k, v in merge(local.controllers, local.shop) : k => v
    if k != "external-dns" || local.p.domain != ""
  }
}

module "pod_identity" {
  source   = "terraform-aws-modules/eks-pod-identity/aws"
  version  = "2.12.0"
  for_each = local.identities

  name            = "${local.p.name}-${each.key}"
  use_name_prefix = false

  attach_aws_ebs_csi_policy       = each.key == "ebs-csi"
  attach_aws_lb_controller_policy = each.key == "lb-controller"

  attach_external_secrets_policy        = each.key == "external-secrets"
  external_secrets_ssm_parameter_arns   = ["arn:aws:ssm:${var.region}:${local.p.account_id}:parameter/${local.p.name}/*"]
  external_secrets_secrets_manager_arns = ["arn:aws:secretsmanager:${var.region}:${local.p.account_id}:secret:${local.p.name}/*"]

  attach_external_dns_policy    = each.key == "external-dns"
  external_dns_hosted_zone_arns = local.p.zone_arn == "" ? [] : [local.p.zone_arn]

  attach_custom_policy = length(each.value.statements) > 0
  policy_statements    = each.value.statements
}

# Kept apart from the module above: the EBS CSI add-on needs its role before the
# cluster module finishes, and an association needs the cluster to exist.
resource "aws_eks_pod_identity_association" "this" {
  for_each        = { for k, v in local.identities : k => v if v.namespace != "" }
  cluster_name    = module.eks.cluster_name
  namespace       = each.value.namespace
  service_account = each.value.service_account
  role_arn        = module.pod_identity[each.key].iam_role_arn
}
