# =============================================================================
# compute.tf  -  Member 3  -  PART A: Amazon Cognito (the login system)
# Paste this at the top of compute.tf. It does not need anyone else's resources.
# =============================================================================

resource "aws_cognito_user_pool" "main" {
  name = "depi-dev-user-pool"

  # Only admins can create users. Nobody can sign up by themselves.
  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 7
  }

  # ABAC attribute. Inside the token it is called "custom:department".
  # Warning: a custom attribute cannot be renamed or removed later.
  schema {
    name                     = "department"
    attribute_data_type      = "String"
    mutable                  = true
    required                 = false
    developer_only_attribute = false

    string_attribute_constraints {
      min_length = 1
      max_length = 50
    }
  }
}

# RBAC groups. They appear in the token as "cognito:groups".
resource "aws_cognito_user_group" "standard_user" {
  name         = "standard-user"
  user_pool_id = aws_cognito_user_pool.main.id
  description  = "Normal users. They can only see their own tasks."
}

resource "aws_cognito_user_group" "admin_auditor" {
  name         = "admin-auditor"
  user_pool_id = aws_cognito_user_pool.main.id
  description  = "Auditors. They can read tasks of their own department."
}

resource "aws_cognito_user_pool_client" "app" {
  name         = "depi-dev-app-client"
  user_pool_id = aws_cognito_user_pool.main.id

  generate_secret = false # a public client (like a web or mobile app)

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH", # simple login for our tests and demo
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  # OAuth 2.0 / OIDC (Hosted UI): authorization-code flow
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]
  callback_urls                        = ["http://localhost:3000/callback"]
  logout_urls                          = ["http://localhost:3000/logout"]

  # Short-lived tokens limit the damage if a token is stolen.
  access_token_validity  = 30
  id_token_validity      = 30
  refresh_token_validity = 1
  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  enable_token_revocation       = true
  prevent_user_existence_errors = "ENABLED"

  # Users may READ their department, but may NOT change it themselves.
  # (If they could write it, any user could make himself a member of another department.)
  read_attributes  = ["email", "custom:department"]
  write_attributes = ["email"]
}

# Hosted login page (needed only for the OAuth/OIDC demo).
# The prefix must be unique in the region and must not contain "aws", "amazon" or "cognito".
resource "aws_cognito_user_pool_domain" "main" {
  domain       = "depi-team-3-auth"
  user_pool_id = aws_cognito_user_pool.main.id
}
# =============================================================================
# compute.tf  -  Member 3  -  PART A: Amazon Cognito (the login system)
# Paste this at the top of compute.tf. It does not need anyone else's resources.
# =============================================================================

resource "aws_cognito_user_pool" "main" {
  name = "depi-dev-user-pool"

  # Only admins can create users. Nobody can sign up by themselves.
  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 7
  }

  # ABAC attribute. Inside the token it is called "custom:department".
  # Warning: a custom attribute cannot be renamed or removed later.
  schema {
    name                     = "department"
    attribute_data_type      = "String"
    mutable                  = true
    required                 = false
    developer_only_attribute = false

    string_attribute_constraints {
      min_length = 1
      max_length = 50
    }
  }
}

# RBAC groups. They appear in the token as "cognito:groups".
resource "aws_cognito_user_group" "standard_user" {
  name         = "standard-user"
  user_pool_id = aws_cognito_user_pool.main.id
  description  = "Normal users. They can only see their own tasks."
}

resource "aws_cognito_user_group" "admin_auditor" {
  name         = "admin-auditor"
  user_pool_id = aws_cognito_user_pool.main.id
  description  = "Auditors. They can read tasks of their own department."
}

resource "aws_cognito_user_pool_client" "app" {
  name         = "depi-dev-app-client"
  user_pool_id = aws_cognito_user_pool.main.id

  generate_secret = false # a public client (like a web or mobile app)

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH", # simple login for our tests and demo
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  # OAuth 2.0 / OIDC (Hosted UI): authorization-code flow
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]
  callback_urls                        = ["http://localhost:3000/callback"]
  logout_urls                          = ["http://localhost:3000/logout"]

  # Short-lived tokens limit the damage if a token is stolen.
  access_token_validity  = 30
  id_token_validity      = 30
  refresh_token_validity = 1
  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  enable_token_revocation       = true
  prevent_user_existence_errors = "ENABLED"

  # Users may READ their department, but may NOT change it themselves.
  # (If they could write it, any user could make himself a member of another department.)
  read_attributes  = ["email", "custom:department"]
  write_attributes = ["email"]
}

# Hosted login page (needed only for the OAuth/OIDC demo).
# The prefix must be unique in the region and must not contain "aws", "amazon" or "cognito".
resource "aws_cognito_user_pool_domain" "main" {
  domain       = "depi-team-3-auth"
  user_pool_id = aws_cognito_user_pool.main.id
}
