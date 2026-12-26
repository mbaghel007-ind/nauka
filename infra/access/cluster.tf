# Rights for the daily cluster. Neither role is used until infra/cluster is ready;
# check both against its real plan then.

# Creating a VPC, EKS and IAM roles needs very broad rights, so this starts as
# admin behind manual approval. Narrow it after the first live run.
resource "aws_iam_role_policy_attachment" "cluster_create" {
  #checkov:skip=CKV_AWS_274:Needs manual approval on main. Narrow it after the first live run.
  role       = aws_iam_role.github["cluster-create"].name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# Runs without approval, so it can remove but not create. Wildcards cover each
# service's read and delete calls; the deny below protects what must survive.
data "aws_iam_policy_document" "cluster_destroy" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [local.state_bucket]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${local.state_bucket}/foundation/terraform.tfstate"]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${local.state_bucket}/cluster/terraform.tfstate"]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_bucket}/cluster/terraform.tfstate.tflock"]
  }

  # Karpenter nodes and load balancers have generated names, so limit by region.
  statement {
    actions = [
      "autoscaling:Describe*", "ec2:Describe*", "eks:Describe*", "eks:List*",
      "elasticloadbalancing:Describe*", "logs:DescribeLogGroups", "logs:ListTagsForResource",
      "ec2:Delete*", "ec2:Detach*", "ec2:Disassociate*", "ec2:ReleaseAddress",
      "ec2:RevokeSecurityGroup*", "ec2:TerminateInstances",
      "elasticloadbalancing:Delete*",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.region]
    }
  }
  statement {
    actions = ["eks:Delete*", "eks:DisassociateAccessPolicy"]
    resources = [
      "arn:aws:eks:${local.regional}:cluster/${var.name}",
      "arn:aws:eks:${local.regional}:*/${var.name}/*",
    ]
  }
  statement {
    actions   = ["logs:DeleteLogGroup"]
    resources = ["arn:aws:logs:${local.regional}:log-group:/aws/eks/${var.name}/*"]
  }
  # Karpenter's interruption queue and the event rules that feed it.
  statement {
    actions = ["sqs:DeleteQueue", "sqs:GetQueueAttributes", "sqs:ListQueueTags"]
    resources = [
      "arn:aws:sqs:${local.regional}:Karpenter-${var.name}",
    ]
  }
  statement {
    actions = [
      "events:DeleteRule", "events:DescribeRule", "events:ListTagsForResource",
      "events:ListTargetsByRule", "events:RemoveTargets",
    ]
    resources = ["arn:aws:events:${local.regional}:rule/Karpenter*"]
  }
  # The EKS modules name some roles and policies themselves.
  statement {
    actions = [
      "iam:DeleteInstanceProfile", "iam:DeletePolicy", "iam:DeletePolicyVersion",
      "iam:DeleteRole", "iam:DeleteRolePolicy", "iam:DetachRolePolicy", "iam:GetInstanceProfile",
      "iam:GetPolicy", "iam:GetPolicyVersion", "iam:GetRole", "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole",
      "iam:ListPolicyVersions", "iam:ListRolePolicies", "iam:RemoveRoleFromInstanceProfile",
    ]
    resources = flatten([for kind in ["role", "policy", "instance-profile"] : [
      for prefix in ["${var.name}-", "system-eks-node-group-", "KarpenterController-"] :
      "arn:aws:iam::${local.account_id}:${kind}/${prefix}*"
    ]])
  }
}

resource "aws_iam_role_policy" "cluster_destroy" {
  name   = "remove-cluster"
  role   = aws_iam_role.github["cluster-destroy"].id
  policy = data.aws_iam_policy_document.cluster_destroy.json
}

# Deny always wins, even over admin. This stops accidents: an admin role could
# still get around it by creating another role, which is why it needs approval.
data "aws_iam_policy_document" "protect_permanent" {
  # Everything except reading: the EKS module looks up the role that runs it.
  statement {
    sid         = "CiAccess"
    effect      = "Deny"
    not_actions = ["iam:Get*", "iam:List*"]
    resources = [
      "arn:aws:iam::${local.account_id}:role/${var.name}-seed-*",
      "arn:aws:iam::${local.account_id}:role/${var.name}-ci-*",
      "arn:aws:iam::${local.account_id}:policy/${var.name}-ci-*",
      "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com",
      "arn:aws:iam::${local.account_id}:oidc-provider/gitlab.com",
    ]
  }
  statement {
    sid       = "BootstrapStack"
    effect    = "Deny"
    actions   = ["cloudformation:*"]
    resources = ["arn:aws:cloudformation:${local.regional}:stack/${var.name}-bootstrap/*"]
  }
  statement {
    sid     = "OtherLayersState"
    effect  = "Deny"
    actions = ["s3:PutObject", "s3:DeleteObject", "s3:DeleteObjectVersion"]
    resources = [
      "${local.state_bucket}/access/*",
      "${local.state_bucket}/foundation/*",
      "${local.state_bucket}/plans/access/*",
      "${local.state_bucket}/plans/foundation/*",
    ]
  }
  statement {
    sid    = "PermanentBuckets"
    effect = "Deny"
    actions = [
      "s3:DeleteBucket", "s3:DeleteBucketPolicy", "s3:PutBucketPolicy",
      "s3:PutBucketPublicAccessBlock", "s3:PutBucketVersioning", "s3:PutLifecycleConfiguration",
    ]
    resources = [local.state_bucket, "arn:aws:s3:::${var.name}-telemetry-${local.account_id}"]
  }
  statement {
    sid    = "PermanentData"
    effect = "Deny"
    actions = [
      "cognito-idp:Delete*", "cognito-idp:UpdateUserPool",
      "dynamodb:DeleteTable", "dynamodb:UpdateTable",
      "ecr:BatchDeleteImage", "ecr:DeleteRepository",
      "sqs:DeleteQueue", "sqs:PurgeQueue",
      "ssm:DeleteParameter", "ssm:DeleteParameters",
    ]
    resources = [
      "arn:aws:cognito-idp:${local.regional}:userpool/*",
      "arn:aws:dynamodb:${local.regional}:table/${var.name}-*",
      "arn:aws:ecr:${local.regional}:repository/${var.name}/*",
      "arn:aws:sqs:${local.regional}:${var.name}-*",
      "arn:aws:ssm:${local.regional}:parameter/${var.name}/*",
    ]
  }
}

resource "aws_iam_policy" "protect_permanent" {
  name   = "${var.name}-ci-protect-permanent"
  policy = data.aws_iam_policy_document.protect_permanent.json
}

resource "aws_iam_role_policy_attachment" "protect_permanent" {
  for_each   = toset(["cluster-create", "cluster-destroy"])
  role       = aws_iam_role.github[each.key].name
  policy_arn = aws_iam_policy.protect_permanent.arn
}
