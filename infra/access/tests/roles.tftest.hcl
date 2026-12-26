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
  target = data.aws_caller_identity.current
  values = { account_id = "000000000000" }
}

variables {
  github_owner    = "octo"
  github_owner_id = "11"
  github_repo     = "ship"
  github_repo_id  = "22"
}

run "roles_trust_only_this_repository_on_main" {
  command = plan

  assert {
    condition = alltrue([
      for k, job in local.github_roles :
      jsondecode(aws_iam_role.github[k].assume_role_policy).Statement[0].Condition.StringEquals == {
        "token.actions.githubusercontent.com:aud"           = "sts.amazonaws.com"
        "token.actions.githubusercontent.com:sub"           = "repo:octo@11/ship@22:${job}"
        "token.actions.githubusercontent.com:repository_id" = "22"
        "token.actions.githubusercontent.com:ref"           = "refs/heads/main"
      }
    ])
    error_message = "Every role must match the exact repository, job type and main branch."
  }

  assert {
    condition = (
      alltrue([for job in values(local.github_roles) : startswith(job, "environment:")]) &&
      length(distinct(values(local.github_roles))) == length(local.github_roles)
    )
    error_message = "Every role needs its own environment, or jobs could use each other's roles."
  }
}

run "unattended_destroy_cannot_create_or_grant" {
  command = plan

  assert {
    condition = length([
      for a in flatten([for s in jsondecode(aws_iam_role_policy.cluster_destroy.policy).Statement : s.Action]) :
      a if a == "*" || can(regex(":(\\*|Add|Associate|Attach|Authorize|Create|Modify|PassRole|Put|Register|Run|Set|Start|Tag|Update)", a)) && a != "s3:PutObject"
    ]) == 0
    error_message = "cluster-destroy runs without approval, so it may only read and remove."
  }

  assert {
    condition = (
      toset([for a in aws_iam_role_policy_attachment.protect_permanent : a.role]) ==
      toset(["nauka-ci-cluster-create", "nauka-ci-cluster-destroy"])
    )
    error_message = "Both cluster roles need the policy that protects the permanent layer."
  }
}

run "deny_blocks_changes_to_ci_roles_but_not_reads" {
  command = plan

  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_policy.protect_permanent.policy).Statement :
      s.Effect == "Deny" && toset(try(s.NotAction, [])) == toset(["iam:Get*", "iam:List*"]) &&
      contains(s.Resource, "arn:aws:iam::000000000000:role/nauka-ci-*") &&
      contains(s.Resource, "arn:aws:iam::000000000000:role/nauka-seed-*")
    ])
    error_message = "Cluster roles may look up the CI roles, but never change them."
  }
}

run "foundation_apply_is_limited_to_our_resources" {
  command = plan

  # AWS does not let these three name a resource. Everything else must.
  assert {
    condition = toset(flatten([
      for s in jsondecode(aws_iam_role_policy.foundation_apply.policy).Statement : s.Action if contains(flatten([s.Resource]), "*")
    ])) == toset(["cognito-idp:CreateUserPool", "cognito-idp:DescribeUserPoolDomain", "ssm:DescribeParameters"])
    error_message = "foundation-apply may only touch this project's resources."
  }

  assert {
    condition = !anytrue([
      for a in flatten([for s in jsondecode(aws_iam_role_policy.foundation_apply.policy).Statement : s.Action]) :
      startswith(a, "iam:") || endswith(a, ":*") || a == "*"
    ])
    error_message = "foundation-apply may not manage access or hold a whole service."
  }
}

run "policies_fit_aws_size_limits" {
  command = plan

  assert {
    condition = (
      length(aws_iam_role_policy.foundation_apply.policy) < 10240 &&
      length(aws_iam_role_policy.cluster_destroy.policy) < 10240 &&
      length(aws_iam_policy.protect_permanent.policy) < 6144
    )
    error_message = "AWS allows 10,240 characters inline per role and 6,144 per managed policy."
  }
}

run "only_cluster_create_is_admin" {
  command = plan

  assert {
    condition     = aws_iam_role_policy_attachment.cluster_create.role == "nauka-ci-cluster-create"
    error_message = "AdministratorAccess belongs only to the approved cluster-create role."
  }
}

run "gitlab_is_off_by_default" {
  command = plan

  assert {
    condition     = length(aws_iam_role.gitlab_build) == 0
    error_message = "No GitLab access without a project path."
  }
}

run "gitlab_trusts_one_project_on_protected_main" {
  command = plan

  variables {
    gitlab_project_path = "octo/ship"
    gitlab_project_id   = "33"
  }

  assert {
    condition = jsondecode(aws_iam_role.gitlab_build[0].assume_role_policy).Statement[0].Condition.StringEquals == {
      "gitlab.com:aud"           = "https://gitlab.com"
      "gitlab.com:sub"           = "project_path:octo/ship:ref_type:branch:ref:main"
      "gitlab.com:project_id"    = "33"
      "gitlab.com:ref_protected" = "true"
    }
    error_message = "GitLab access must match one project, by ID, on protected main."
  }

  assert {
    condition     = aws_iam_role_policy.gitlab_build[0].policy == aws_iam_role_policy.build.policy
    error_message = "GitLab may only push images, like the GitHub build job."
  }
}

run "gitlab_needs_both_path_and_id" {
  command = plan

  variables {
    gitlab_project_path = "octo/ship"
  }

  expect_failures = [var.gitlab_project_id]
}
