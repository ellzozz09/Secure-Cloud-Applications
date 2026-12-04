
output "cognito_user_pool_id" {
  description = "Cognito User Pool ID"
  value       = aws_cognito_user_pool.main.id
}

output "cognito_app_client_id" {
  description = "Cognito App Client ID (used to log in)"
  value       = aws_cognito_user_pool_client.app.id
}

output "cognito_hosted_ui_url" {
  description = "Base URL of the Cognito Hosted UI (OAuth/OIDC demo)"
  value       = "https://${aws_cognito_user_pool_domain.main.domain}.auth.us-east-1.amazoncognito.com"
}


