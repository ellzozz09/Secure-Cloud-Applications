# Alarms used by the incident response playbook.

variable "alarm_email" {
  description = "Optional email address for alarm notifications. Empty disables it."
  type        = string
  default     = ""
}

# Not KMS-encrypted: CloudWatch alarms cannot publish to a topic that uses the
# AWS-managed SNS key. Alarm messages contain metric data only.
resource "aws_sns_topic" "alarms" {
  name = "${var.project_name}-alarms"
}

resource "aws_sns_topic_subscription" "email" {
  count = var.alarm_email == "" ? 0 : 1

  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

locals {
  alarms = {
    dlq-messages = {
      namespace  = "AWS/SQS"
      metric     = "ApproximateNumberOfMessagesVisible"
      statistic  = "Maximum"
      threshold  = 0
      dimensions = { QueueName = aws_sqs_queue.dlq.name }
    }
    lambda-errors = {
      namespace  = "AWS/Lambda"
      metric     = "Errors"
      statistic  = "Sum"
      threshold  = 0
      dimensions = { FunctionName = aws_lambda_function.api.function_name }
    }
    api-4xx = {
      namespace  = "AWS/ApiGateway"
      metric     = "4XXError"
      statistic  = "Sum"
      threshold  = 50
      dimensions = { ApiName = aws_api_gateway_rest_api.tasks.name, Stage = var.environment }
    }
    api-5xx = {
      namespace  = "AWS/ApiGateway"
      metric     = "5XXError"
      statistic  = "Sum"
      threshold  = 5
      dimensions = { ApiName = aws_api_gateway_rest_api.tasks.name, Stage = var.environment }
    }
    waf-blocked = {
      namespace  = "AWS/WAFV2"
      metric     = "BlockedRequests"
      statistic  = "Sum"
      threshold  = 50
      dimensions = { WebACL = "${var.project_name}-regional-waf", Region = var.aws_region, Rule = "ALL" }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "main" {
  for_each = local.alarms

  alarm_name          = "${var.project_name}-${each.key}"
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  statistic           = each.value.statistic
  threshold           = each.value.threshold
  dimensions          = each.value.dimensions
  comparison_operator = "GreaterThanThreshold"
  period              = 300
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alarms.arn]
}
