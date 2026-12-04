
# ------------------------------------------------------------
# VPC
# ------------------------------------------------------------

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

# ------------------------------------------------------------
# Subnets
# ------------------------------------------------------------

output "public_subnet_ids" {
  description = "Map of public subnet IDs"
  value       = { for k, v in aws_subnet.public : k => v.id }
}

output "private_subnet_ids" {
  description = "Map of private subnet IDs"
  value       = { for k, v in aws_subnet.private : k => v.id }
}

# ------------------------------------------------------------
# Route Tables
# ------------------------------------------------------------

output "public_route_table_id" {
  description = "Public route table ID"
  value       = aws_route_table.public.id
}

output "private_route_table_id" {
  description = "Private route table ID"
  value       = aws_route_table.private.id
}

# ------------------------------------------------------------
# VPC Gateway Endpoints
# ------------------------------------------------------------

output "s3_gateway_endpoint_id" {
  description = "S3 VPC Gateway Endpoint ID"
  value       = aws_vpc_endpoint.s3.id
}

output "dynamodb_gateway_endpoint_id" {
  description = "DynamoDB VPC Gateway Endpoint ID"
  value       = aws_vpc_endpoint.dynamodb.id
}

# ------------------------------------------------------------
# DynamoDB
# ------------------------------------------------------------

output "dynamodb_table_name" {
  description = "DynamoDB tasks table name"
  value       = aws_dynamodb_table.tasks.name
}

output "dynamodb_table_arn" {
  description = "DynamoDB tasks table ARN"
  value       = aws_dynamodb_table.tasks.arn
}

# ------------------------------------------------------------
# SQS
# ------------------------------------------------------------

output "sqs_queue_url" {
  description = "Main SQS queue URL"
  value       = aws_sqs_queue.tasks.url
}

output "sqs_queue_arn" {
  description = "Main SQS queue ARN for IAM policies and integrations"
  value       = aws_sqs_queue.tasks.arn
}

output "sqs_dlq_url" {
  description = "Dead Letter Queue URL"
  value       = aws_sqs_queue.dlq.url
}

output "sqs_dlq_arn" {
  description = "Dead Letter Queue ARN"
  value       = aws_sqs_queue.dlq.arn
}

# ------------------------------------------------------------
# Secrets Manager
# ------------------------------------------------------------

output "worker_secret_arn" {
  description = "Secrets Manager secret ARN for worker parameters"
  value       = aws_secretsmanager_secret.worker_config.arn
}

# ------------------------------------------------------------
# CloudWatch
# ------------------------------------------------------------

output "cloudwatch_dashboard_name" {
  description = "CloudWatch Dashboard name"
  value       = aws_cloudwatch_dashboard.main.dashboard_name
}

# ------------------------------------------------------------
# AWS Backup
# ------------------------------------------------------------

output "backup_vault_name" {
  description = "AWS Backup Vault name"
  value       = aws_backup_vault.main.name
}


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


