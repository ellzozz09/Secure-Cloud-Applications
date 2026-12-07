# Canonical worker platform resources: ECR, ECS Fargate and worker security group.

variable "worker_image_tag" {
  description = "Immutable ECR image tag used by the first task definition."
  type        = string
  default     = "bootstrap"
}

resource "aws_ecr_repository" "worker" {
  name                 = "depi/background-worker"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_security_group" "worker" {
  name        = "${var.project_name}-worker-sg"
  description = "Worker tasks: no inbound, HTTPS outbound only"
  vpc_id      = aws_vpc.main.id

  egress {
    description = "HTTPS to AWS service endpoints"
    protocol    = "tcp"
    from_port   = 443
    to_port     = 443
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-worker-sg"
  }
}

resource "aws_ecs_cluster" "main" {
  name = "${var.project_name}-cluster"

  setting {
    name  = "containerInsights"
    value = "disabled" # cost guardrail; enable for the demo if approved
  }
}

resource "aws_ecs_task_definition" "worker" {
  family                   = "${var.project_name}-worker"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_worker_task.arn

  container_definitions = jsonencode([
    {
      name                   = "worker"
      image                  = "${aws_ecr_repository.worker.repository_url}:${var.worker_image_tag}"
      essential              = true
      user                   = "10001:10001"
      readonlyRootFilesystem = true
      linuxParameters = {
        capabilities = { drop = ["ALL"] }
      }
      environment = [
        {
          name  = "AWS_XRAY_DAEMON_ADDRESS"
          value = "127.0.0.1:2000"
        }
      ]
      secrets = [
        for key in ["QUEUE_NAME", "DYNAMODB_TABLE", "AWS_REGION", "MAX_BATCH_SIZE", "POLL_WAIT_SECOND"] : {
          name      = key
          valueFrom = "${aws_secretsmanager_secret.worker_config.arn}:${key}::"
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.worker.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = "worker"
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
          awslogs-group         = aws_cloudwatch_log_group.worker.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = "xray-daemon"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "worker" {
  name            = "${var.project_name}-worker"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.worker.arn
  launch_type     = "FARGATE"
  desired_count   = 0

  network_configuration {
    subnets          = [for subnet in aws_subnet.public : subnet.id]
    security_groups  = [aws_security_group.worker.id]
    assign_public_ip = true
  }

  # Deployment and demo scaling happen outside Terraform.
  lifecycle {
    ignore_changes = [desired_count, task_definition]
  }
}

output "ecr_repository_url" {
  description = "Worker image repository URL"
  value       = aws_ecr_repository.worker.repository_url
}

output "ecs_cluster_name" {
  description = "Worker ECS cluster name"
  value       = aws_ecs_cluster.main.name
}

output "ecs_service_name" {
  description = "Worker ECS service name"
  value       = aws_ecs_service.worker.name
}
