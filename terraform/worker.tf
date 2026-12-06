# ------------------------------------------------------------
# Member 4 - Container Security
# ECR, ECS Fargate Worker
# ------------------------------------------------------------

# 1. ECR Repository

resource "aws_ecr_repository" "worker" {
  name                 = "${var.project_name}-worker"
  image_tag_mutability = "MUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Name        = "${var.project_name}-worker"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# 2. ECS Cluster

resource "aws_ecs_cluster" "worker" {
  name = "${var.project_name}-worker-cluster"

  tags = {
    Name        = "${var.project_name}-worker-cluster"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# 3. S3 Prefix List for ECR image layer downloads

data "aws_prefix_list" "s3" {
  name = "com.amazonaws.${var.aws_region}.s3"
}

# 4. Worker Security Group

resource "aws_security_group" "worker" {
  name        = "${var.project_name}-worker-sg"
  description = "Security group for ECS worker tasks"
  vpc_id      = aws_vpc.main.id

  # HTTPS access to VPC interface endpoints
  egress {
    description = "HTTPS to VPC endpoints"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  # HTTPS access to S3 Gateway Endpoint
  egress {
    description     = "HTTPS to S3"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    prefix_list_ids = [data.aws_prefix_list.s3.id]
  }

  tags = {
    Name        = "${var.project_name}-worker-sg"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# 5. ECS Task Definition

resource "aws_ecs_task_definition" "worker" {
  family                   = "${var.project_name}-worker"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512

  execution_role_arn = aws_iam_role.ecs_execution.arn
  task_role_arn      = aws_iam_role.ecs_worker_task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "worker"
      image     = "${aws_ecr_repository.worker.repository_url}:dev"
      essential = true

      environment = [
        {
          name  = "AWS_XRAY_DAEMON_ADDRESS"
          value = "127.0.0.1:2000"
        }
      ]

      secrets = [
        {
          name      = "QUEUE_NAME"
          valueFrom = "${aws_secretsmanager_secret.worker_config.arn}:QUEUE_NAME::"
        },
        {
          name      = "DYNAMODB_TABLE"
          valueFrom = "${aws_secretsmanager_secret.worker_config.arn}:DYNAMODB_TABLE::"
        },
        {
          name      = "AWS_REGION"
          valueFrom = "${aws_secretsmanager_secret.worker_config.arn}:AWS_REGION::"
        },
        {
          name      = "MAX_BATCH_SIZE"
          valueFrom = "${aws_secretsmanager_secret.worker_config.arn}:MAX_BATCH_SIZE::"
        },
        {
          name      = "POLL_WAIT_SECOND"
          valueFrom = "${aws_secretsmanager_secret.worker_config.arn}:POLL_WAIT_SECOND::"
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.worker.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "worker"
        }
      }
    },
    {
      name      = "xray-daemon"
      image     = "public.ecr.aws/xray/aws-xray-daemon:3.x"
      essential = false
      portMappings = [
        {
          containerPort = 2000
          hostPort      = 2000
          protocol      = "udp"
        }
      ]
      command = [
        "--bind", "0.0.0.0:2000",
        "--bind-tcp", "0.0.0.0:2000"
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.worker.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "xray-daemon"
        }
    } }
  ])

  tags = {
    Name        = "${var.project_name}-worker-task"
    Environment = var.environment
    ManagedBy   = "terraform"
  }

  depends_on = [
    aws_iam_role_policy_attachment.ecs_execution_managed,
    aws_iam_role_policy.ecs_execution_secrets,
    aws_iam_role_policy.ecs_worker_permissions,
    aws_iam_role_policy_attachment.ecs_worker_xray
  ]
}

# 6. ECS Fargate Service

resource "aws_ecs_service" "worker" {
  name            = "${var.project_name}-worker-service"
  cluster         = aws_ecs_cluster.worker.id
  task_definition = aws_ecs_task_definition.worker.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  platform_version = "LATEST"

  enable_execute_command = false

  network_configuration {
    subnets = [
      for subnet in aws_subnet.private : subnet.id
    ]

    security_groups  = [aws_security_group.worker.id]
    assign_public_ip = false
  }

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  tags = {
    Name        = "${var.project_name}-worker-service"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}
