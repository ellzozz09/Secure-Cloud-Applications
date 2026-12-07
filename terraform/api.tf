# Tasks API: Lambda, API Gateway REST API, Cognito authorizer, logging,
# throttling and WAF association.
# Build the package before plan/apply: python scripts/package_lambda.py

variable "lambda_package_path" {
  description = "Path to the Lambda ZIP built by scripts/package_lambda.py."
  type        = string
  default     = "../build/lambda.zip"
}

variable "api_throttle_rate_limit" {
  description = "Steady-state requests per second allowed on the API stage."
  type        = number
  default     = 10
}

variable "api_throttle_burst_limit" {
  description = "Burst request limit on the API stage."
  type        = number
  default     = 20
}

locals {
  lambda_name = "${var.project_name}-tasks-api"

  api_methods = {
    create = { method = "POST", resource_id = aws_api_gateway_resource.tasks.id }
    list   = { method = "GET", resource_id = aws_api_gateway_resource.tasks.id }
    get    = { method = "GET", resource_id = aws_api_gateway_resource.task.id }
  }
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.lambda_name}"
  retention_in_days = 7
}

resource "aws_lambda_function" "api" {
  function_name    = local.lambda_name
  role             = aws_iam_role.lambda_api.arn
  runtime          = "python3.12"
  handler          = "handler.lambda_handler"
  filename         = var.lambda_package_path
  source_code_hash = fileexists(var.lambda_package_path) ? filebase64sha256(var.lambda_package_path) : null
  timeout          = 10
  memory_size      = 256

  environment {
    variables = {
      TABLE_NAME      = aws_dynamodb_table.tasks.name
      QUEUE_URL       = aws_sqs_queue.tasks.url
      USER_INDEX_NAME = "UserSubIndex"
      LOG_LEVEL       = "INFO"
    }
  }

  tracing_config {
    mode = "Active"
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy_attachment.lambda_logs,
    aws_iam_role_policy_attachment.lambda_app,
    aws_iam_role_policy_attachment.lambda_xray
  ]
}

resource "aws_api_gateway_rest_api" "tasks" {
  name        = "${var.project_name}-tasks-api"
  description = "Background Task Manager API"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

resource "aws_api_gateway_resource" "tasks" {
  rest_api_id = aws_api_gateway_rest_api.tasks.id
  parent_id   = aws_api_gateway_rest_api.tasks.root_resource_id
  path_part   = "tasks"
}

resource "aws_api_gateway_resource" "task" {
  rest_api_id = aws_api_gateway_rest_api.tasks.id
  parent_id   = aws_api_gateway_resource.tasks.id
  path_part   = "{taskId}"
}

resource "aws_api_gateway_authorizer" "cognito" {
  name            = "${var.project_name}-cognito"
  rest_api_id     = aws_api_gateway_rest_api.tasks.id
  type            = "COGNITO_USER_POOLS"
  provider_arns   = [aws_cognito_user_pool.main.arn]
  identity_source = "method.request.header.Authorization"
}

resource "aws_api_gateway_method" "api" {
  for_each = local.api_methods

  rest_api_id   = aws_api_gateway_rest_api.tasks.id
  resource_id   = each.value.resource_id
  http_method   = each.value.method
  authorization = "COGNITO_USER_POOLS"
  authorizer_id = aws_api_gateway_authorizer.cognito.id
}

resource "aws_api_gateway_integration" "api" {
  for_each = local.api_methods

  rest_api_id             = aws_api_gateway_rest_api.tasks.id
  resource_id             = each.value.resource_id
  http_method             = aws_api_gateway_method.api[each.key].http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.api.invoke_arn
}

resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowTasksApiInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.tasks.execution_arn}/*/*"
}

resource "aws_api_gateway_deployment" "tasks" {
  rest_api_id = aws_api_gateway_rest_api.tasks.id

  triggers = {
    redeployment = sha1(jsonencode([
      local.api_methods,
      aws_api_gateway_resource.tasks.path_part,
      aws_api_gateway_resource.task.path_part,
      {
        id              = aws_api_gateway_authorizer.cognito.id
        type            = aws_api_gateway_authorizer.cognito.type
        identity_source = aws_api_gateway_authorizer.cognito.identity_source
        provider_arns   = aws_api_gateway_authorizer.cognito.provider_arns
      },
      {
        for key, method in aws_api_gateway_method.api : key => {
          http_method   = method.http_method
          resource_id   = method.resource_id
          authorization = method.authorization
          authorizer_id = method.authorizer_id
        }
      },
      {
        for key, integration in aws_api_gateway_integration.api : key => {
          type                    = integration.type
          integration_http_method = integration.integration_http_method
          uri                     = integration.uri
        }
      }
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [aws_api_gateway_integration.api]
}

# Account-level setting (one per region) required for API Gateway logging.
resource "aws_api_gateway_account" "main" {
  cloudwatch_role_arn = aws_iam_role.apigw_logs.arn

  depends_on = [aws_iam_role_policy_attachment.apigw_logs]
}

resource "aws_api_gateway_stage" "dev" {
  rest_api_id          = aws_api_gateway_rest_api.tasks.id
  deployment_id        = aws_api_gateway_deployment.tasks.id
  stage_name           = var.environment
  xray_tracing_enabled = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api.arn
    format = jsonencode({
      requestId    = "$context.requestId"
      requestTime  = "$context.requestTime"
      ip           = "$context.identity.sourceIp"
      httpMethod   = "$context.httpMethod"
      resourcePath = "$context.resourcePath"
      status       = "$context.status"
      sub          = "$context.authorizer.claims.sub"
    })
  }

  depends_on = [aws_api_gateway_account.main]
}

resource "aws_api_gateway_method_settings" "all" {
  rest_api_id = aws_api_gateway_rest_api.tasks.id
  stage_name  = aws_api_gateway_stage.dev.stage_name
  method_path = "*/*"

  settings {
    metrics_enabled        = true
    logging_level          = "ERROR"
    data_trace_enabled     = false
    throttling_rate_limit  = var.api_throttle_rate_limit
    throttling_burst_limit = var.api_throttle_burst_limit
  }
}

resource "aws_wafv2_web_acl_association" "api" {
  resource_arn = aws_api_gateway_stage.dev.arn
  web_acl_arn  = aws_wafv2_web_acl.api.arn
}

output "api_invoke_url" {
  description = "Base URL of the Tasks API stage"
  value       = aws_api_gateway_stage.dev.invoke_url
}

output "lambda_function_arn" {
  description = "Tasks API Lambda ARN"
  value       = aws_lambda_function.api.arn
}
