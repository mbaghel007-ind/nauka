data "aws_caller_identity" "current" {}

locals {
  account_id    = data.aws_caller_identity.current.account_id
  envs          = toset(["dev", "prod"])
  services      = toset(["web", "catalog", "orders", "fulfilment"])
  telemetry_arn = "arn:aws:s3:::${var.name}-telemetry-${local.account_id}"
}

# --- Container registries --------------------------------------------------

resource "aws_ecr_repository" "service" {
  #checkov:skip=CKV_AWS_51:Tags are immutable except cosign signature tags, see below.
  for_each             = local.services
  name                 = "${var.name}/${each.key}"
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"

  # cosign appends to its signature tag, so only that tag may change.
  image_tag_mutability_exclusion_filter {
    filter      = "sha256-*"
    filter_type = "WILDCARD"
  }

  image_scanning_configuration { scan_on_push = true }
}

resource "aws_ecr_lifecycle_policy" "service" {
  for_each   = aws_ecr_repository.service
  repository = each.value.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the newest 30 images"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 30 }
      action       = { type = "expire" }
    }]
  })
}

# --- Application data. On-demand billing, so idle cost is close to zero, and
# --- it survives the daily cluster destroy.

resource "aws_dynamodb_table" "orders" {
  for_each     = local.envs
  name         = "${var.name}-${each.key}-orders"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "order_id"

  deletion_protection_enabled = true

  attribute {
    name = "order_id"
    type = "S"
  }
  attribute {
    name = "customer_id"
    type = "S"
  }
  attribute {
    name = "created_at"
    type = "S"
  }

  global_secondary_index {
    name            = "by-customer"
    projection_type = "ALL"
    key_schema {
      attribute_name = "customer_id"
      key_type       = "HASH"
    }
    key_schema {
      attribute_name = "created_at"
      key_type       = "RANGE"
    }
  }

  point_in_time_recovery { enabled = true }
}

resource "aws_sqs_queue" "orders_dlq" {
  for_each                  = local.envs
  name                      = "${var.name}-${each.key}-orders-dlq"
  message_retention_seconds = 1209600 # 14 days, the most AWS allows.
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "orders" {
  for_each                   = local.envs
  name                       = "${var.name}-${each.key}-orders"
  visibility_timeout_seconds = 60
  # Nothing reads this queue while the cluster is gone, so 7 days rather than the
  # default 4. Shorter than the failed-message queue, which counts from the same start.
  message_retention_seconds = 604800
  receive_wait_time_seconds = 20
  sqs_managed_sse_enabled   = true
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.orders_dlq[each.key].arn
    maxReceiveCount     = 4
  })
}

# --- Logs and traces, kept across cluster rebuilds ------------------------

resource "aws_s3_bucket" "telemetry" {
  #checkov:skip=CKV_AWS_18:Access logs would need another bucket and nobody would read them.
  #checkov:skip=CKV_AWS_21:Logs and traces expire after 14 days, so old versions have no use.
  #checkov:skip=CKV_AWS_144:Short-lived telemetry is not worth copying to a second region.
  #checkov:skip=CKV2_AWS_62:Nothing needs to react to new log files.
  bucket = "${var.name}-telemetry-${local.account_id}"
}

resource "aws_s3_bucket_public_access_block" "telemetry" {
  bucket                  = aws_s3_bucket.telemetry.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_iam_policy_document" "telemetry" {
  statement {
    sid       = "DenyPlainHttp"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [local.telemetry_arn, "${local.telemetry_arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "telemetry" {
  bucket = aws_s3_bucket.telemetry.id
  policy = data.aws_iam_policy_document.telemetry.json
}

resource "aws_s3_bucket_lifecycle_configuration" "telemetry" {
  bucket = aws_s3_bucket.telemetry.id
  rule {
    id     = "expire"
    status = "Enabled"
    filter {}
    expiration { days = 14 }
    abort_incomplete_multipart_upload { days_after_initiation = 2 }
  }
}

# --- Secrets. SSM standard parameters are free, unlike Secrets Manager. ----

# Ephemeral and write-only: the password never reaches the plan or the state.
ephemeral "random_password" "grafana" {
  length  = 24
  special = false
}

resource "aws_ssm_parameter" "grafana" {
  name             = "/${var.name}/grafana/admin-password"
  type             = "SecureString"
  value_wo         = ephemeral.random_password.grafana.result
  value_wo_version = 1 # Increase to set a new password.
}

# --- Spending alerts ------------------------------------------------------

resource "aws_budgets_budget" "monthly" {
  name         = "${var.name}-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = [50, 80, 100]
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.budget_email]
    }
  }
}

# --- Optional domain ------------------------------------------------------

data "aws_route53_zone" "this" {
  count        = var.domain == "" ? 0 : 1
  name         = var.domain
  private_zone = false
}

resource "aws_acm_certificate" "this" {
  count                     = var.domain == "" ? 0 : 1
  domain_name               = var.domain
  subject_alternative_names = ["*.${var.domain}"]
  validation_method         = "DNS"
  lifecycle { create_before_destroy = true }
}

# The apex and wildcard names share one validation record, hence one resource.
resource "aws_route53_record" "validation" {
  count           = var.domain == "" ? 0 : 1
  zone_id         = data.aws_route53_zone.this[0].zone_id
  name            = tolist(aws_acm_certificate.this[0].domain_validation_options)[0].resource_record_name
  type            = tolist(aws_acm_certificate.this[0].domain_validation_options)[0].resource_record_type
  records         = [tolist(aws_acm_certificate.this[0].domain_validation_options)[0].resource_record_value]
  ttl             = 60
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "this" {
  count                   = var.domain == "" ? 0 : 1
  certificate_arn         = aws_acm_certificate.this[0].arn
  validation_record_fqdns = [aws_route53_record.validation[0].fqdn]
}
