# Optional: off until a GitLab project is set. Lets its pipeline push images, and
# nothing else.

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
      identifiers = ["arn:aws:iam::${local.account_id}:oidc-provider/gitlab.com"]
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
    # The path can change hands; the ID cannot.
    condition {
      test     = "StringEquals"
      variable = "gitlab.com:project_id"
      values   = [var.gitlab_project_id]
    }
    condition {
      test     = "StringEquals"
      variable = "gitlab.com:ref_protected"
      values   = ["true"]
    }
  }
}

resource "aws_iam_role" "gitlab_build" {
  count              = var.gitlab_project_path == "" ? 0 : 1
  name               = "${var.name}-ci-gitlab-build"
  assume_role_policy = data.aws_iam_policy_document.gitlab_trust[0].json
  depends_on         = [aws_iam_openid_connect_provider.gitlab]
}

resource "aws_iam_role_policy" "gitlab_build" {
  count  = var.gitlab_project_path == "" ? 0 : 1
  name   = "ecr-push"
  role   = aws_iam_role.gitlab_build[0].id
  policy = data.aws_iam_policy_document.ecr_push.json
}
