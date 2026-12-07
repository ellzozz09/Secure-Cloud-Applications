# ---------------------------------------------------------
# GitHub Actions OIDC Identity Provider
# ---------------------------------------------------------

resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"

  client_id_list = [
    "sts.amazonaws.com"
  ]

  tags = {
    Name = "${var.project_name}-github-oidc"
  }
}

# ---------------------------------------------------------
# GitHub Actions IAM Role
# ---------------------------------------------------------

resource "aws_iam_role" "github_oidc" {
  name = "${var.project_name}-github-oidc-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Federated = aws_iam_openid_connect_provider.github.arn
        }

        Action = "sts:AssumeRoleWithWebIdentity"

        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = "repo:${var.github_repository}:ref:refs/heads/main"
          }
        }
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-github-oidc-role"
  }
}

# ---------------------------------------------------------
# GitHub Actions Terraform State Policy
# ---------------------------------------------------------

resource "aws_iam_policy" "github_terraform_state" {
  name        = "${var.project_name}-github-terraform-state"
  description = "Restricted Terraform remote state access for GitHub Actions."

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "ListTerraformStatePath"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::depi-team-3-tfstate"

        Condition = {
          StringLike = {
            "s3:prefix" = [
              "project/terraform.tfstate"
            ]
          }
        }
      },
      {
        Sid    = "ReadTerraformState"
        Effect = "Allow"
        Action = ["s3:GetObject"]

        Resource = "arn:aws:s3:::depi-team-3-tfstate/project/terraform.tfstate"
      },
      {
        Sid    = "ManageTerraformStateLock"
        Effect = "Allow"

        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]

        Resource = "arn:aws:s3:::depi-team-3-tfstate/project/terraform.tfstate.tflock"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-github-terraform-state"
  }
}

resource "aws_iam_role_policy_attachment" "github_terraform_state" {
  role       = aws_iam_role.github_oidc.name
  policy_arn = aws_iam_policy.github_terraform_state.arn
}

# ---------------------------------------------------------
# Lambda API Execution Role
# ---------------------------------------------------------

resource "aws_iam_role" "lambda_api" {
  name = "${var.project_name}-lambda-api-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "lambda.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-lambda-api-role"
  }
}

# ---------------------------------------------------------
# Lambda API CloudWatch Logs Policy
# ---------------------------------------------------------

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_api.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# ---------------------------------------------------------
# Lambda API X-Ray Policy
# ---------------------------------------------------------

resource "aws_iam_role_policy_attachment" "lambda_xray" {
  role       = aws_iam_role.lambda_api.name
  policy_arn = "arn:aws:iam::aws:policy/AWSXRayDaemonWriteAccess"
}


# ---------------------------------------------------------
# Lambda API Application Permissions
# ---------------------------------------------------------

resource "aws_iam_policy" "lambda_app" {
  name        = "${var.project_name}-lambda-app-policy"
  description = "Least-privilege access to the tasks DynamoDB table and SQS queue."

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "DynamoDBItemOperations"
        Effect = "Allow"

        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:UpdateItem"
        ]

        Resource = "arn:aws:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${var.project_name}-tasks-table"
      },
      {
        Sid    = "DynamoDBQuery"
        Effect = "Allow"
        Action = "dynamodb:Query"

        Resource = [
          "arn:aws:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${var.project_name}-tasks-table",
          "arn:aws:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${var.project_name}-tasks-table/index/UserSubIndex"
        ]
      },
      {
        Sid      = "PublishTasksToSQS"
        Effect   = "Allow"
        Action   = "sqs:SendMessage"
        Resource = "arn:aws:sqs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:${var.project_name}-tasks-queue"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-lambda-app-policy"
  }
}

resource "aws_iam_role_policy_attachment" "lambda_app" {
  role       = aws_iam_role.lambda_api.name
  policy_arn = aws_iam_policy.lambda_app.arn
}


# ---------------------------------------------------------
# ECS Task Execution Role
# ---------------------------------------------------------

resource "aws_iam_role" "ecs_execution" {
  name = "${var.project_name}-ecs-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-ecs-execution-role"
  }
}


# ---------------------------------------------------------
# ECS Task Execution Role Permissions
# ---------------------------------------------------------

resource "aws_iam_policy" "ecs_execution" {
  name        = "${var.project_name}-ecs-execution-policy"
  description = "Least-privilege permissions for ECS task startup."

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "ECRAuthorization"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "PullWorkerImage"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = "arn:aws:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository/depi/background-worker"
      },
      {
        Sid    = "WriteWorkerLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:/depi/dev/worker:*"
      },
      {
        Sid      = "ReadWorkerRuntimeSecret"
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = "arn:aws:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:${var.project_name}/worker/runtime-config-*"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-ecs-execution-policy"
  }
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = aws_iam_policy.ecs_execution.arn
}


# ---------------------------------------------------------
# ECS Worker Task Role
# ---------------------------------------------------------

resource "aws_iam_role" "ecs_worker_task" {
  name = "${var.project_name}-ecs-worker-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-ecs-worker-task-role"
  }
}

# ---------------------------------------------------------
# ECS Worker Task Application Permissions
# ---------------------------------------------------------

resource "aws_iam_policy" "ecs_worker_app" {
  name        = "${var.project_name}-ecs-worker-app-policy"
  description = "Least-privilege access for the ECS worker to process tasks."

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ConsumeTasksFromSQS"
        Effect = "Allow"

        Action = [
          "sqs:GetQueueUrl",
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage"
        ]

        Resource = aws_sqs_queue.tasks.arn
      },
      {
        Sid      = "UpdateTaskStatus"
        Effect   = "Allow"
        Action   = "dynamodb:UpdateItem"
        Resource = aws_dynamodb_table.tasks.arn
      },
      {
        Sid    = "WriteXRayTraces"
        Effect = "Allow"

        Action = [
          "xray:PutTraceSegments",
          "xray:PutTelemetryRecords"
        ]

        Resource = "*"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-ecs-worker-app-policy"
  }
}

resource "aws_iam_role_policy_attachment" "ecs_worker_app" {
  role       = aws_iam_role.ecs_worker_task.name
  policy_arn = aws_iam_policy.ecs_worker_app.arn
}

# ---------------------------------------------------------
# API Gateway CloudWatch Logs Role
# ---------------------------------------------------------

resource "aws_iam_role" "apigw_logs" {
  name = "${var.project_name}-apigw-logs-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "apigateway.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-apigw-logs-role"
  }
}

resource "aws_iam_role_policy_attachment" "apigw_logs" {
  role       = aws_iam_role.apigw_logs.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
}
# ---------------------------------------------------------
# ECS Execution Role Permissions
# ---------------------------------------------------------

resource "aws_iam_role_policy_attachment" "ecs_execution_managed" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ecs_execution_secrets" {
  name = "${var.project_name}-ecs-execution-secrets"
  role = aws_iam_role.ecs_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = aws_secretsmanager_secret.worker_config.arn
      }
    ]
  })
}

# ---------------------------------------------------------
# ECS Worker Task Role Permissions
# ---------------------------------------------------------

resource "aws_iam_role_policy" "ecs_worker_permissions" {
  name = "${var.project_name}-ecs-worker-permissions"
  role = aws_iam_role.ecs_worker_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReceiveAndDeleteWorkerMessages"
        Effect = "Allow"
        Action = [
          "sqs:GetQueueUrl",
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage"
        ]
        Resource = aws_sqs_queue.tasks.arn
      },
      {
        Sid      = "UpdateTaskStatus"
        Effect   = "Allow"
        Action   = ["dynamodb:UpdateItem"]
        Resource = aws_dynamodb_table.tasks.arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_worker_xray" {
  role       = aws_iam_role.ecs_worker_task.name
  policy_arn = "arn:aws:iam::aws:policy/AWSXRayDaemonWriteAccess"
}
