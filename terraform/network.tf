
# ------------------------------------------------------------
# Availability Zones
# ------------------------------------------------------------

data "aws_availability_zones" "available" {
  state = "available"
}

# Official AWS IPv4 ranges for S3 and DynamoDB in this region.
# These ranges are used by the private NACL because NACLs are stateless.
data "aws_ip_ranges" "s3" {
  regions  = [var.aws_region]
  services = ["s3"]
}

data "aws_ip_ranges" "dynamodb" {
  regions  = [var.aws_region]
  services = ["dynamodb"]
}

locals {
  # Use two available AZs instead of hardcoding AZ names.
  azs = slice(data.aws_availability_zones.available.names, 0, 2)

  # Merge and de-duplicate the AWS service CIDRs.
  aws_service_cidrs = sort(tolist(toset(concat(
    data.aws_ip_ranges.s3.cidr_blocks,
    data.aws_ip_ranges.dynamodb.cidr_blocks
  ))))

  # Start service rules at 200; internal VPC rules use 100 and 110.
  aws_service_cidr_rules = {
    for index, cidr in local.aws_service_cidrs :
    cidr => 200 + index
  }
}

# ------------------------------------------------------------
# 1. Multi-AZ VPC
# ------------------------------------------------------------

resource "aws_vpc" "main" {
  cidr_block           = "10.20.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

# ------------------------------------------------------------
# 2. Internet Gateway
# ------------------------------------------------------------

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

# ------------------------------------------------------------
# 3. Public Subnets
# ------------------------------------------------------------

resource "aws_subnet" "public" {
  for_each = {
    a = { cidr = "10.20.1.0/24", az = local.azs[0] }
    b = { cidr = "10.20.2.0/24", az = local.azs[1] }
  }

  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.project_name}-public-${each.key}"
    Tier = "public"
  }
}

# ------------------------------------------------------------
# 4. Private Subnets
# ------------------------------------------------------------

resource "aws_subnet" "private" {
  for_each = {
    a = { cidr = "10.20.11.0/24", az = local.azs[0] }
    b = { cidr = "10.20.12.0/24", az = local.azs[1] }
  }

  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value.cidr
  availability_zone = each.value.az

  tags = {
    Name = "${var.project_name}-private-${each.key}"
    Tier = "private"
  }
}

# ------------------------------------------------------------
# 5. Public Route Table
# ------------------------------------------------------------

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "${var.project_name}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# ------------------------------------------------------------
# 6. Private Route Table
# No NAT Gateway. Private workloads use the S3 and DynamoDB
# Gateway Endpoints for those AWS services.
# ------------------------------------------------------------

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}

resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}

# ------------------------------------------------------------
# 7. S3 and DynamoDB Gateway Endpoints
# ------------------------------------------------------------

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = {
    Name = "${var.project_name}-s3-endpoint"
  }
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = {
    Name = "${var.project_name}-dynamodb-endpoint"
  }
}

# ------------------------------------------------------------
# 8. Public Network ACL
# ------------------------------------------------------------

resource "aws_network_acl" "public" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = [for subnet in aws_subnet.public : subnet.id]

  # Inbound HTTPS
  ingress {
    protocol   = "tcp"
    rule_no    = 100
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 443
    to_port    = 443
  }

  # Inbound ephemeral ports for response traffic
  ingress {
    protocol   = "tcp"
    rule_no    = 110
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 1024
    to_port    = 65535
  }

  # Outbound HTTPS
  egress {
    protocol   = "tcp"
    rule_no    = 100
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 443
    to_port    = 443
  }

  # Outbound ephemeral ports for response traffic
  egress {
    protocol   = "tcp"
    rule_no    = 110
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 1024
    to_port    = 65535
  }

  tags = {
    Name = "${var.project_name}-public-nacl"
  }
}

# ------------------------------------------------------------
# 9. Private Network ACL
#
# IMPORTANT:
# Keep this aws_network_acl resource free of inline ingress
# and egress blocks. The individual rules below are managed
# with aws_network_acl_rule resources.
# ------------------------------------------------------------

resource "aws_network_acl" "private" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = [for subnet in aws_subnet.private : subnet.id]

  tags = {
    Name = "${var.project_name}-private-nacl"
  }
}

# Private subnet inbound HTTPS from resources inside this VPC.
resource "aws_network_acl_rule" "private_ingress_vpc_https" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 100
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = aws_vpc.main.cidr_block
  from_port      = 443
  to_port        = 443
}

# Private subnet inbound ephemeral return traffic from the VPC.
resource "aws_network_acl_rule" "private_ingress_vpc_ephemeral" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 110
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = aws_vpc.main.cidr_block
  from_port      = 1024
  to_port        = 65535
}

# Private subnet outbound HTTPS to resources inside this VPC.
resource "aws_network_acl_rule" "private_egress_vpc_https" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 100
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = aws_vpc.main.cidr_block
  from_port      = 443
  to_port        = 443
}

# Private subnet outbound ephemeral traffic within this VPC.
resource "aws_network_acl_rule" "private_egress_vpc_ephemeral" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 110
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = aws_vpc.main.cidr_block
  from_port      = 1024
  to_port        = 65535
}

# Allow outbound HTTPS to the published S3 and DynamoDB
# IPv4 CIDR ranges in the configured AWS region.
resource "aws_network_acl_rule" "private_egress_aws_services_https" {
  for_each = local.aws_service_cidr_rules

  network_acl_id = aws_network_acl.private.id
  rule_number    = each.value
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = each.key
  from_port      = 443
  to_port        = 443
}

# NACLs are stateless: allow inbound ephemeral return traffic
# from the S3 and DynamoDB service CIDR ranges.
resource "aws_network_acl_rule" "private_ingress_aws_services_ephemeral" {
  for_each = local.aws_service_cidr_rules

  network_acl_id = aws_network_acl.private.id
  rule_number    = each.value
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = each.key
  from_port      = 1024
  to_port        = 65535
}

# ------------------------------------------------------------
# 10. CloudWatch Log Groups
# ------------------------------------------------------------

resource "aws_cloudwatch_log_group" "api" {
  name              = "/depi/dev/api"
  retention_in_days = 7

  tags = {
    Name = "${var.project_name}-api-logs"
  }
}

resource "aws_cloudwatch_log_group" "worker" {
  name              = "/depi/dev/worker"
  retention_in_days = 7

  tags = {
    Name = "${var.project_name}-worker-logs"
  }
}

# ------------------------------------------------------------
# 11. CloudWatch Dashboard
#
# SQS and DynamoDB metrics use resources defined in this
# Terraform configuration.
#
# API Gateway, Lambda and ECS widgets are intentionally not
# configured yet. Their dimensions must match the actual
# resource names created by Members 3 and 4.
# ------------------------------------------------------------

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${var.project_name}-observability-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6

        properties = {
          title  = "SQS Queue and DLQ Depth"
          region = var.aws_region
          stat   = "Average"
          period = 60

          metrics = [
            [
              "AWS/SQS",
              "ApproximateNumberOfMessagesVisible",
              "QueueName",
              aws_sqs_queue.tasks.name
            ],
            [
              "AWS/SQS",
              "ApproximateNumberOfMessagesVisible",
              "QueueName",
              aws_sqs_queue.dlq.name
            ]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6

        properties = {
          title  = "DynamoDB Read/Write Capacity and Throttles"
          region = var.aws_region
          stat   = "Sum"
          period = 60

          metrics = [
            [
              "AWS/DynamoDB",
              "ConsumedReadCapacityUnits",
              "TableName",
              aws_dynamodb_table.tasks.name
            ],
            [
              "AWS/DynamoDB",
              "ConsumedWriteCapacityUnits",
              "TableName",
              aws_dynamodb_table.tasks.name
            ],
            [
              "AWS/DynamoDB",
              "ThrottledRequests",
              "TableName",
              aws_dynamodb_table.tasks.name
            ]
          ]
        }
      }
    ]
  })
}
