# Rights to change infra/foundation. If that layer gets a domain, add Route 53
# and ACM here first.

data "aws_iam_policy_document" "foundation_apply" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [local.state_bucket]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${local.state_bucket}/foundation/terraform.tfstate"]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_bucket}/foundation/terraform.tfstate.tflock"]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${local.state_bucket}/plans/foundation/*"]
  }

  statement {
    actions = [
      "ecr:CreateRepository", "ecr:DeleteLifecyclePolicy", "ecr:DeleteRepository",
      "ecr:DescribeRepositories", "ecr:GetLifecyclePolicy", "ecr:ListTagsForResource",
      "ecr:PutImageScanningConfiguration", "ecr:PutImageTagMutability",
      "ecr:PutLifecyclePolicy", "ecr:TagResource", "ecr:UntagResource",
    ]
    resources = ["arn:aws:ecr:${local.regional}:repository/${var.name}/*"]
  }
  statement {
    actions = [
      "dynamodb:CreateTable", "dynamodb:DeleteTable", "dynamodb:DescribeContinuousBackups",
      "dynamodb:DescribeTable", "dynamodb:DescribeTimeToLive", "dynamodb:ListTagsOfResource",
      "dynamodb:TagResource", "dynamodb:UntagResource", "dynamodb:UpdateContinuousBackups",
      "dynamodb:UpdateTable",
    ]
    resources = ["arn:aws:dynamodb:${local.regional}:table/${var.name}-*"]
  }
  statement {
    actions = [
      "sqs:CreateQueue", "sqs:DeleteQueue", "sqs:GetQueueAttributes", "sqs:GetQueueUrl",
      "sqs:ListQueueTags", "sqs:SetQueueAttributes", "sqs:TagQueue", "sqs:UntagQueue",
    ]
    resources = ["arn:aws:sqs:${local.regional}:${var.name}-*"]
  }
  # GetBucket* reads bucket settings, never the objects inside.
  statement {
    actions = [
      "s3:CreateBucket", "s3:DeleteBucket", "s3:GetAccelerateConfiguration", "s3:GetBucket*",
      "s3:GetEncryptionConfiguration", "s3:GetLifecycleConfiguration",
      "s3:GetReplicationConfiguration", "s3:ListBucket", "s3:ListTagsForResource",
      "s3:PutBucketPolicy", "s3:PutBucketPublicAccessBlock", "s3:PutBucketTagging",
      "s3:PutLifecycleConfiguration", "s3:TagResource", "s3:UntagResource",
    ]
    resources = ["arn:aws:s3:::${var.name}-telemetry-${local.account_id}"]
  }
  # Reading a parameter returns its secret, so name this one, never a wildcard.
  statement {
    actions = [
      "ssm:AddTagsToResource", "ssm:DeleteParameter", "ssm:GetParameter",
      "ssm:ListTagsForResource", "ssm:PutParameter", "ssm:RemoveTagsFromResource",
    ]
    resources = ["arn:aws:ssm:${local.regional}:parameter/${var.name}/grafana/admin-password"]
  }
  # Cannot be limited to one parameter. It returns no values.
  statement {
    actions   = ["ssm:DescribeParameters"]
    resources = ["*"]
  }
  statement {
    actions = [
      "budgets:ListTagsForResource", "budgets:ModifyBudget", "budgets:TagResource",
      "budgets:UntagResource", "budgets:ViewBudget",
    ]
    resources = ["arn:aws:budgets::${local.account_id}:budget/${var.name}-*"]
  }
  # Pool IDs are random, so rights cannot be limited by name. No user management.
  statement {
    actions = [
      "cognito-idp:CreateUserPoolClient", "cognito-idp:CreateUserPoolDomain",
      "cognito-idp:DeleteUserPool", "cognito-idp:DeleteUserPoolClient",
      "cognito-idp:DeleteUserPoolDomain", "cognito-idp:DescribeUserPool",
      "cognito-idp:DescribeUserPoolClient", "cognito-idp:GetUserPoolMfaConfig",
      "cognito-idp:ListTagsForResource", "cognito-idp:SetUserPoolMfaConfig",
      "cognito-idp:TagResource", "cognito-idp:UntagResource", "cognito-idp:UpdateUserPool",
      "cognito-idp:UpdateUserPoolClient",
    ]
    resources = ["arn:aws:cognito-idp:${local.regional}:userpool/*"]
  }
  # Neither action supports naming a resource.
  statement {
    actions   = ["cognito-idp:CreateUserPool", "cognito-idp:DescribeUserPoolDomain"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "foundation_apply" {
  name   = "manage-foundation"
  role   = aws_iam_role.github["foundation-apply"].id
  policy = data.aws_iam_policy_document.foundation_apply.json
}
