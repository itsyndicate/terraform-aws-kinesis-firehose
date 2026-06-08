# Complete example — Firehose with CloudWatch Metric Stream
# For logs, use a separate module instance (see below)

# --- Metrics instance ---
module "firehose_metrics" {
  source = "../../"

  name_prefix           = "myapp-prod-use1-metrics"
  firehose_endpoint_url = "https://aws-api.newrelic.com/firehose/v1"
  secret_arn            = var.newrelic_secret_arn

  firehose_buffering_size     = 5
  firehose_buffering_interval = 60
  firehose_content_encoding   = "GZIP"

  create_s3_bucket        = true
  s3_backup_mode          = "FailedDataOnly"
  s3_backup_prefix        = "metrics-backup/"
  s3_bucket_force_destroy = false

  create_metric_stream        = true
  metric_stream_output_format = "opentelemetry1_0"
  include_metric_filters = {
    "AWS/ECS"            = ["CPUUtilization", "MemoryUtilization"]
    "AWS/RDS"            = ["DatabaseConnections", "FreeStorageSpace", "CPUUtilization"]
    "AWS/CloudFront"     = ["Requests", "BytesDownloaded", "4xxErrorRate", "5xxErrorRate"]
    "AWS/ApplicationELB" = ["RequestCount", "TargetResponseTime", "HTTPCode_Target_5XX_Count"]
  }

  tags = {
    Environment = "prod"
    ManagedBy   = "terraform"
    Purpose     = "newrelic-metrics"
  }
}

# --- Logs instance (separate Firehose) ---
module "firehose_logs" {
  source = "../../"

  name_prefix                  = "myapp-prod-use1-logs"
  firehose_endpoint_url        = "https://aws-api.newrelic.com/firehose/v1"
  firehose_endpoint_access_key = var.newrelic_license_key

  firehose_buffering_size     = 5
  firehose_buffering_interval = 300

  # S3 backup — use existing bucket
  create_s3_bucket        = false
  existing_s3_bucket_name = var.existing_backup_bucket_name

  # Enable CloudWatch Logs subscriptions
  create_log_subscriptions = true
  log_filter_pattern       = "" # empty = all log events
  log_group_names = [
    "/aws/ecs/myapp-prod-use1-backend",
    "/aws/ecs/myapp-prod-use1-ingestion",
    "/aws/cloudfront/myapp-prod-use1-cloudfront",
    "/aws/rds/instance/myapp-prod-use1-rds/postgresql",
    "/aws/rds/instance/myapp-prod-use1-rds/upgrade",
  ]

  tags = {
    Environment = "prod"
    ManagedBy   = "terraform"
    Purpose     = "newrelic-logs"
  }
}

# ------------------------------------------------------------------------------
# Variables
# ------------------------------------------------------------------------------

variable "newrelic_secret_arn" {
  description = "ARN of Secrets Manager secret with NR license key. Secret must be: { \"api_key\": \"<key>\" }"
  type        = string
}

variable "newrelic_license_key" {
  description = "New Relic Ingest License Key"
  type        = string
  sensitive   = true
}

variable "existing_backup_bucket_name" {
  description = "Name of an existing S3 bucket for Firehose failed delivery backup"
  type        = string
  default     = ""
}

# ------------------------------------------------------------------------------
# Outputs
# ------------------------------------------------------------------------------

output "metrics_firehose_arn" {
  value = module.firehose_metrics.firehose_arn
}

output "metrics_stream_arn" {
  value = module.firehose_metrics.metric_stream_arn
}

output "logs_firehose_arn" {
  value = module.firehose_logs.firehose_arn
}

output "logs_subscription_filters" {
  value = module.firehose_logs.log_subscription_filter_names
}
