
# ------------------------------------------------------------
# 1. DynamoDB Table
# Encryption at rest, Point-in-Time Recovery and UserSubIndex GSI
# ------------------------------------------------------------

resource "aws_dynamodb_table" "tasks" {
  name         = "${var.project_name}-tasks-table"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "task_id"

  attribute {
    name = "task_id"
    type = "S"
  }

  attribute {
    name = "user_sub"
    type = "S"
  }

  attribute {
    name = "created_at"
    type = "S"
  }

  global_secondary_index {
    name            = "UserSubIndex"
    hash_key        = "user_sub"
    range_key       = "created_at"
    projection_type = "ALL"
  }

  server_side_encryption {
    enabled = true
  }

  point_in_time_recovery {
    enabled = true
  }

  tags = {
    Name        = "${var.project_name}-tasks-table"
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

# ------------------------------------------------------------
# 2. Dead Letter Queue (DLQ)
# ------------------------------------------------------------

resource "aws_sqs_queue" "dlq" {
  name                      = "${var.project_name}-tasks-dlq"
  sqs_managed_sse_enabled   = true
  message_retention_seconds = 1209600 # 14 days

  tags = {
    Name        = "${var.project_name}-tasks-dlq"
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

# ------------------------------------------------------------
# 3. Main SQS Queue
# Encryption, Redrive Policy and Long Polling
# ------------------------------------------------------------

resource "aws_sqs_queue" "tasks" {
  name                       = "${var.project_name}-tasks-queue"
  sqs_managed_sse_enabled    = true
  visibility_timeout_seconds = 30

  # Enable long polling to reduce empty ReceiveMessage requests.
  receive_wait_time_seconds = 20

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })

  tags = {
    Name        = "${var.project_name}-tasks-queue"
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

# ------------------------------------------------------------
# 4. Secrets Manager
# Worker Runtime Configuration
# ------------------------------------------------------------

resource "aws_secretsmanager_secret" "worker_config" {
  name        = "${var.project_name}/worker/runtime-config"
  description = "Runtime configuration parameters for worker service"

  tags = {
    Name        = "${var.project_name}-worker-config"
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

resource "aws_secretsmanager_secret_version" "worker_config_val" {
  secret_id = aws_secretsmanager_secret.worker_config.id

  secret_string = jsonencode({
    QUEUE_NAME       = aws_sqs_queue.tasks.name
    DLQ_NAME         = aws_sqs_queue.dlq.name
    DYNAMODB_TABLE   = aws_dynamodb_table.tasks.name
    AWS_REGION       = var.aws_region
    MAX_BATCH_SIZE   = 10
    POLL_WAIT_SECOND = 20
  })
}

# ------------------------------------------------------------
# 5. AWS Backup Vault
# ------------------------------------------------------------

resource "aws_backup_vault" "main" {
  name = "${var.project_name}-backup-vault"

  tags = {
    Name        = "${var.project_name}-backup-vault"
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

# ------------------------------------------------------------
# 6. AWS Backup IAM Role
# ------------------------------------------------------------

data "aws_iam_policy_document" "backup_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "backup" {
  name               = "${var.project_name}-aws-backup-role"
  assume_role_policy = data.aws_iam_policy_document.backup_assume_role.json

  tags = {
    Name        = "${var.project_name}-aws-backup-role"
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

resource "aws_iam_role_policy_attachment" "backup_policy" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_iam_role_policy_attachment" "restore_policy" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
}

# ------------------------------------------------------------
# 7. AWS Backup Plan
# Daily backup at 02:00 UTC
# Retention: 14 days
# ------------------------------------------------------------

resource "aws_backup_plan" "daily_dynamodb" {
  name = "${var.project_name}-daily-dynamodb-plan"

  rule {
    rule_name         = "daily-backup"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 2 * * ? *)"

    lifecycle {
      delete_after = 14
    }
  }

  tags = {
    Name        = "${var.project_name}-daily-dynamodb-plan"
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "terraform"
  }
}

# ------------------------------------------------------------
# 8. AWS Backup Selection
# Select the DynamoDB Tasks Table
# ------------------------------------------------------------

resource "aws_backup_selection" "dynamodb_tasks" {
  iam_role_arn = aws_iam_role.backup.arn
  name         = "${var.project_name}-dynamodb-backup-selection"
  plan_id      = aws_backup_plan.daily_dynamodb.id

  resources = [
    aws_dynamodb_table.tasks.arn
  ]
}
