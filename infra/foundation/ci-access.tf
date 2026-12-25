# CI gets short-lived AWS credentials through OIDC. No access keys exist.

locals {
  # GitHub changed the default subject for repositories created after
  # 15 July 2026: it now embeds numeric IDs. Both forms are exact matches here.
  github_prefixes = [
    "repo:${var.github_owner}/${var.github_repo}",
    "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}",
  ]
  github_provider_arn = "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"

  github_roles = {
    # Any pull request from this repository (not from forks): read-only.
    plan = "pull_request"
    # Only jobs in the "platform" GitHub environment: can change infrastructure.
    apply = "environment:platform"
    # Only the main branch: can push images.
    build = "ref:refs/heads/main"
  }
}

resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_github_oidc_provider ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_trust" {
  for_each = local.github_roles
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [local.github_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [for p in local.github_prefixes : "${p}:${each.value}"]
    }
  }
}

resource "aws_iam_role" "github" {
  for_each             = local.github_roles
  name                 = "${var.name}-github-${each.key}"
  assume_role_policy   = data.aws_iam_policy_document.github_trust[each.key].json
  max_session_duration = 7200
  depends_on           = [aws_iam_openid_connect_provider.github]
}

resource "aws_iam_role_policy_attachment" "plan" {
  role       = aws_iam_role.github["plan"].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# Creating a VPC, EKS and IAM roles needs very broad rights, so this is admin.
# The "platform" environment is what protects it: add a required reviewer there.
resource "aws_iam_role_policy_attachment" "apply" {
  role       = aws_iam_role.github["apply"].name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

data "aws_iam_policy_document" "ecr_push" {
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
    resources = [for r in aws_ecr_repository.service : r.arn]
  }
}

resource "aws_iam_role_policy" "build" {
  name   = "ecr-push"
  role   = aws_iam_role.github["build"].id
  policy = data.aws_iam_policy_document.ecr_push.json
}

# --- GitLab (optional) ----------------------------------------------------

resource "aws_iam_openid_connect_provider" "gitlab" {
  count          = var.gitlab_project_path == "" ? 0 : 1
  url            = "https://gitlab.com"
  client_id_list = ["https://gitlab.com"]
}

data "aws_iam_policy_document" "gitlab_trust" {
  count = var.gitlab_project_path == "" ? 0 : 1
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.gitlab[0].arn]
    }
    condition {
      test     = "StringEquals"
      variable = "gitlab.com:aud"
      values   = ["https://gitlab.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "gitlab.com:sub"
      values   = ["project_path:${var.gitlab_project_path}:ref_type:branch:ref:main"]
    }
  }
}

resource "aws_iam_role" "gitlab_build" {
  count              = var.gitlab_project_path == "" ? 0 : 1
  name               = "${var.name}-gitlab-build"
  assume_role_policy = data.aws_iam_policy_document.gitlab_trust[0].json
}

resource "aws_iam_role_policy" "gitlab_build" {
  count  = var.gitlab_project_path == "" ? 0 : 1
  name   = "ecr-push"
  role   = aws_iam_role.gitlab_build[0].id
  policy = data.aws_iam_policy_document.ecr_push.json
}
