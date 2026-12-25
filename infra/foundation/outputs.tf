# Read by the cluster layer through remote state.
output "platform" {
  value = {
    name              = var.name
    region            = var.region
    account_id        = local.account_id
    registry          = "${local.account_id}.dkr.ecr.${var.region}.amazonaws.com/${var.name}"
    repo_url          = "https://github.com/${var.github_owner}/${var.github_repo}.git"
    github_repository = "${var.github_owner}/${var.github_repo}"
    gitlab_project    = var.gitlab_project_path
    telemetry_bucket  = aws_s3_bucket.telemetry.bucket
    domain            = var.domain
    zone_arn          = var.domain == "" ? "" : data.aws_route53_zone.this[0].arn
    certificate_arn   = var.domain == "" ? "" : aws_acm_certificate_validation.this[0].certificate_arn
    grafana_parameter = aws_ssm_parameter.grafana.name
    cognito = {
      user_pool_id = aws_cognito_user_pool.this.id
      issuer       = "https://cognito-idp.${var.region}.amazonaws.com/${aws_cognito_user_pool.this.id}"
      client_id    = aws_cognito_user_pool_client.web.id
      login_url    = "https://${aws_cognito_user_pool_domain.this.domain}.auth.${var.region}.amazoncognito.com"
    }
    environments = {
      for env in local.envs : env => {
        orders_table     = aws_dynamodb_table.orders[env].name
        orders_table_arn = aws_dynamodb_table.orders[env].arn
        orders_queue_url = aws_sqs_queue.orders[env].url
        orders_queue_arn = aws_sqs_queue.orders[env].arn
      }
    }
  }
}

output "github_role_arns" {
  value = { for k, r in aws_iam_role.github : k => r.arn }
}

output "gitlab_build_role_arn" {
  value = one(aws_iam_role.gitlab_build[*].arn)
}
