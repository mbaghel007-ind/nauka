# What each pipeline job may do in AWS. Jobs log in through OIDC; no keys exist.
# The roles that run this layer live in infra/bootstrap.

data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  state_bucket = "arn:aws:s3:::${var.name}-tfstate-${local.account_id}"
  regional     = "${var.region}:${local.account_id}"
  subject      = "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}"

  # Role => the only kind of GitHub job that can use it, always from main.
  # Each has its own environment. Without one, every job on main looks the same to
  # AWS, so an image build could also use the role that saves Terraform plans.
  # scripts/bootstrap.sh decides which environments need approval.
  github_roles = {
    foundation-apply = "environment:foundation"
    cluster-create   = "environment:cluster-create"
    cluster-destroy  = "environment:cluster-destroy"
    build            = "environment:build"
  }
}

data "aws_iam_policy_document" "github_trust" {
  #checkov:skip=CKV_AWS_358:The subject is an exact match; Checkov does not know the format with IDs. Tested in tests/.
  for_each = local.github_roles
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = ["arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${local.subject}:${each.value}"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:repository_id"
      values   = [var.github_repo_id]
    }
    # An environment subject does not name the branch, so check it separately.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:ref"
      values   = ["refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github" {
  for_each           = local.github_roles
  name               = "${var.name}-ci-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.github_trust[each.key].json
  # Creating or destroying a cluster can take longer than the default hour.
  max_session_duration = startswith(each.key, "cluster-") ? 7200 : 3600
}

# --- Image push -----------------------------------------------------------

data "aws_iam_policy_document" "ecr_push" {
  # This action does not support naming a resource.
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:CompleteLayerUpload",
      "ecr:DescribeImages", "ecr:GetDownloadUrlForLayer", "ecr:InitiateLayerUpload",
      "ecr:ListImages", "ecr:PutImage", "ecr:UploadLayerPart",
    ]
    resources = ["arn:aws:ecr:${local.regional}:repository/${var.name}/*"]
  }
}

resource "aws_iam_role_policy" "build" {
  name   = "ecr-push"
  role   = aws_iam_role.github["build"].id
  policy = data.aws_iam_policy_document.ecr_push.json
}
