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
  github_owner = "octo"
  github_repo  = "ship"
  budget_email = "alerts@example.com"
}

run "permanent_data_is_protected" {
  command = plan

  assert {
    condition     = alltrue([for t in aws_dynamodb_table.orders : t.deletion_protection_enabled])
    error_message = "Order tables must have deletion protection."
  }
  assert {
    condition     = aws_cognito_user_pool.this.deletion_protection == "ACTIVE"
    error_message = "The user pool must have deletion protection."
  }
  assert {
    condition     = !aws_s3_bucket.telemetry.force_destroy && alltrue([for r in aws_ecr_repository.service : !coalesce(r.force_delete, false)])
    error_message = "Buckets and registries must not delete their contents."
  }
}

run "orders_can_be_restored" {
  command = plan

  assert {
    condition     = alltrue([for t in aws_dynamodb_table.orders : t.point_in_time_recovery[0].enabled])
    error_message = "Order tables need point-in-time recovery."
  }
}

run "orders_wait_while_the_cluster_is_gone" {
  command = plan

  assert {
    condition = alltrue([
      for env, q in aws_sqs_queue.orders :
      q.message_retention_seconds >= 604800 &&
      aws_sqs_queue.orders_dlq[env].message_retention_seconds > q.message_retention_seconds
    ])
    error_message = "Keep orders for a week, and failed orders longer than that."
  }
}

run "logs_are_private_and_expire" {
  command = plan

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.telemetry.block_public_acls,
      aws_s3_bucket_public_access_block.telemetry.block_public_policy,
      aws_s3_bucket_public_access_block.telemetry.ignore_public_acls,
      aws_s3_bucket_public_access_block.telemetry.restrict_public_buckets,
    ])
    error_message = "The log bucket must never be public."
  }
  assert {
    condition = (
      jsondecode(aws_s3_bucket_policy.telemetry.policy).Statement[0].Effect == "Deny" &&
      jsondecode(aws_s3_bucket_policy.telemetry.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"
    )
    error_message = "The log bucket must refuse unencrypted connections."
  }
  assert {
    condition     = one(aws_s3_bucket_lifecycle_configuration.telemetry.rule[0].expiration).days == 14
    error_message = "Logs and traces expire after 14 days."
  }
}

run "budget_warns_before_the_limit" {
  command = plan

  assert {
    condition     = toset([for n in aws_budgets_budget.monthly.notification : n.threshold]) == toset([50, 80, 100])
    error_message = "Send budget alerts at 50%, 80% and 100%."
  }
}

run "no_public_sign_up" {
  command = plan

  assert {
    condition     = aws_cognito_user_pool.this.admin_create_user_config[0].allow_admin_create_user_only
    error_message = "Only administrators may create users."
  }
}

run "browser_login_is_safe" {
  command = plan

  variables {
    domain = ""
  }

  assert {
    condition = (
      !aws_cognito_user_pool_client.web.generate_secret &&
      toset(aws_cognito_user_pool_client.web.allowed_oauth_flows) == toset(["code"])
    )
    error_message = "The browser client has no secret and never gets tokens in a URL."
  }
  assert {
    condition = alltrue([
      for url in aws_cognito_user_pool_client.web.callback_urls :
      startswith(url, "https://") || startswith(url, "http://localhost:")
    ])
    error_message = "Only send logins back to HTTPS addresses or this computer."
  }
}
