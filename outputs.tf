# ------------------------------------------------------------------------------
# Firehose
# ------------------------------------------------------------------------------

output "firehose_arn" {
  description = "ARN of the Kinesis Firehose delivery stream"
  value       = aws_kinesis_firehose_delivery_stream.this.arn
}

output "firehose_name" {
  description = "Name of the Kinesis Firehose delivery stream"
  value       = aws_kinesis_firehose_delivery_stream.this.name
}

# ------------------------------------------------------------------------------
# S3 backup bucket
# ------------------------------------------------------------------------------

output "s3_bucket_id" {
  description = "ID (name) of the S3 backup bucket"
  value       = local.s3_bucket_name
}

output "s3_bucket_arn" {
  description = "ARN of the S3 backup bucket"
  value       = local.s3_bucket_arn
}

# ------------------------------------------------------------------------------
# IAM — Firehose role
# ------------------------------------------------------------------------------

output "firehose_iam_role_arn" {
  description = "ARN of the IAM role used by Kinesis Firehose. Empty string if external role was provided."
  value       = local.create_firehose_role ? aws_iam_role.firehose[0].arn : var.firehose_role_arn
}

output "firehose_iam_role_name" {
  description = "Name of the IAM role used by Kinesis Firehose. Empty string if external role was provided."
  value       = local.create_firehose_role ? aws_iam_role.firehose[0].name : ""
}

# ------------------------------------------------------------------------------
# CloudWatch Metric Stream (optional)
# ------------------------------------------------------------------------------

output "metric_stream_arn" {
  description = "ARN of the CloudWatch Metric Stream. Empty string if not created."
  value       = var.create_metric_stream ? aws_cloudwatch_metric_stream.this[0].arn : ""
}

output "metric_stream_name" {
  description = "Name of the CloudWatch Metric Stream. Empty string if not created."
  value       = var.create_metric_stream ? aws_cloudwatch_metric_stream.this[0].name : ""
}

output "metric_stream_iam_role_arn" {
  description = "ARN of the IAM role used by CloudWatch Metric Stream. Empty string if not created."
  value       = var.create_metric_stream ? aws_iam_role.metric_stream[0].arn : ""
}

# ------------------------------------------------------------------------------
# CloudWatch Logs subscriptions (optional)
# ------------------------------------------------------------------------------

output "log_subscription_filter_names" {
  description = "Map of log group name → subscription filter name. Empty map if not created."
  value = {
    for k, v in aws_cloudwatch_log_subscription_filter.this : k => v.name
  }
}

output "cwlogs_iam_role_arn" {
  description = "ARN of the IAM role used by CloudWatch Logs to write to Firehose. Empty string if not created."
  value       = var.create_log_subscriptions ? aws_iam_role.cwlogs[0].arn : ""
}
