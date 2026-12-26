# Lives in this layer so users and the pool ID survive cluster rebuilds.

locals {
  # Browsers only allow the login flow over HTTPS or on localhost.
  app_urls = concat(
    ["http://localhost:8080/", "http://localhost:8081/"],
    var.domain == "" ? [] : ["https://shop.${var.domain}/", "https://shop-dev.${var.domain}/"],
  )
}

resource "aws_cognito_user_pool" "this" {
  name                     = var.name
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]
  mfa_configuration        = "OPTIONAL"
  deletion_protection      = "ACTIVE"

  software_token_mfa_configuration { enabled = true }

  # Nobody can sign themselves up. A manual workflow will create users.
  admin_create_user_config { allow_admin_create_user_only = true }

  password_policy {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = false
    temporary_password_validity_days = 7
  }
}

# Users see this name in the login URL, so it must not contain the account ID.
resource "random_id" "login_domain" {
  byte_length = 4
}

resource "aws_cognito_user_pool_domain" "this" {
  domain       = "${var.name}-${random_id.login_domain.hex}"
  user_pool_id = aws_cognito_user_pool.this.id
}

resource "aws_cognito_user_pool_client" "web" {
  name         = "web"
  user_pool_id = aws_cognito_user_pool.this.id

  # A browser cannot keep a secret, so there is none. The web app must use PKCE
  # instead: Cognito only checks it when the app sends a code challenge.
  generate_secret                      = false
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]
  callback_urls                        = local.app_urls
  logout_urls                          = local.app_urls
  prevent_user_existence_errors        = "ENABLED"
  enable_token_revocation              = true
  access_token_validity                = 60
  id_token_validity                    = 60
  refresh_token_validity               = 1
  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }
}
