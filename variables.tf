# ------------------------------------------------------------------------------
# General
# ------------------------------------------------------------------------------

variable "name_prefix" {
  description = "Prefix for all resource names created by this module (e.g. 'beana-prod-use1')"
  type        = string
}

# tflint-ignore: terraform_unused_declarations
variable "tags" {
  description = "Tags to apply to all resources created by this module"
  type        = map(string)
  default     = {}
}

# ------------------------------------------------------------------------------
# Firehose IAM
# ------------------------------------------------------------------------------

variable "firehose_role_arn" {
  description = "ARN of an existing IAM role to use for Firehose. If set, module will not create a role."
  type        = string
  default     = ""
}

# ------------------------------------------------------------------------------
# Firehose destination
# ------------------------------------------------------------------------------

variable "firehose_endpoint_url" {
  description = "HTTP endpoint URL to deliver records to (e.g. New Relic ingest URL)"
  type        = string
}

variable "firehose_endpoint_access_key" {
  description = <<-EOT
    Plain-text access key / API key for the HTTP endpoint.
    Stored as sensitive in state. Mutually exclusive with secret_arn.
  EOT
  type        = string
  sensitive   = true
  default     = ""
}

variable "secret_arn" {
  description = <<-EOT
    ARN of an AWS Secrets Manager secret containing the endpoint access key.
    Firehose retrieves the key at runtime — the value is never stored in Terraform state.
    Mutually exclusive with firehose_endpoint_access_key.

    The secret must be a JSON object with the following format:
      { "api_key": "<your-key>" }

    Firehose will fail to authenticate if the secret format is incorrect.
  EOT
  type        = string
  default     = ""
}

variable "firehose_buffering_size" {
  description = "Buffer size in MB before flushing to the endpoint (1-128)"
  type        = number
  default     = 5

  validation {
    condition     = var.firehose_buffering_size >= 1 && var.firehose_buffering_size <= 128
    error_message = "firehose_buffering_size must be between 1 and 128 MB."
  }
}

variable "firehose_buffering_interval" {
  description = "Buffer interval in seconds before flushing to the endpoint (60-900)"
  type        = number
  default     = 300

  validation {
    condition     = var.firehose_buffering_interval >= 60 && var.firehose_buffering_interval <= 900
    error_message = "firehose_buffering_interval must be between 60 and 900 seconds."
  }
}

variable "firehose_content_encoding" {
  description = "Content encoding for the HTTP endpoint payload. GZIP reduces size, NONE for raw."
  type        = string
  default     = "GZIP"

  validation {
    condition     = contains(["GZIP", "NONE"], var.firehose_content_encoding)
    error_message = "firehose_content_encoding must be GZIP or NONE."
  }
}

# ------------------------------------------------------------------------------
# S3 backup bucket
# ------------------------------------------------------------------------------

variable "create_s3_bucket" {
  description = "Whether to create a new S3 bucket for Firehose failed-delivery backup"
  type        = bool
  default     = true
}

variable "existing_s3_bucket_name" {
  description = "Name of an existing S3 bucket to use for backup. Required when create_s3_bucket = false."
  type        = string
  default     = ""
}

variable "s3_backup_prefix" {
  description = "S3 key prefix for failed-delivery backup objects"
  type        = string
  default     = "firehose-backup/"
}

variable "s3_backup_mode" {
  description = "S3 backup mode for Firehose. FailedDataOnly (recommended) or AllData."
  type        = string
  default     = "FailedDataOnly"

  validation {
    condition     = contains(["FailedDataOnly", "AllData"], var.s3_backup_mode)
    error_message = "s3_backup_mode must be FailedDataOnly or AllData."
  }
}

variable "s3_bucket_force_destroy" {
  description = "Whether to force-delete the S3 bucket even if it contains objects (useful in dev/test)"
  type        = bool
  default     = false
}

# ------------------------------------------------------------------------------
# CloudWatch Metric Stream (optional)
# ------------------------------------------------------------------------------

variable "create_metric_stream" {
  description = "Whether to create a CloudWatch Metric Stream pointing to this Firehose"
  type        = bool
  default     = false
}

variable "include_metric_filters" {
  description = <<-EOT
    Map of CloudWatch namespace to list of metric names to include in the stream.
    An empty list means all metrics within that namespace are included.

    Example:
      {
        "AWS/ECS"        = ["CPUUtilization", "MemoryUtilization"]
        "AWS/RDS"        = ["DatabaseConnections", "FreeStorageSpace"]
        "AWS/CloudFront" = []
      }
  EOT
  type        = map(list(string))
  default     = {}
}

variable "metric_stream_output_format" {
  description = "Output format for the metric stream. opentelemetry1.0 recommended for New Relic."
  type        = string
  default     = "opentelemetry1.0"

  validation {
    condition     = contains(["json", "opentelemetry0.7", "opentelemetry1.0"], var.metric_stream_output_format)
    error_message = "metric_stream_output_format must be json, opentelemetry0.7 or opentelemetry1.0."
  }
}

# ------------------------------------------------------------------------------
# CloudWatch Logs subscription filters (optional)
# ------------------------------------------------------------------------------

variable "create_log_subscriptions" {
  description = "Whether to create CloudWatch Logs subscription filters pointing to this Firehose"
  type        = bool
  default     = false
}

variable "log_group_names" {
  description = "List of CloudWatch Log Group names to subscribe to this Firehose. Required when create_log_subscriptions = true."
  type        = list(string)
  default     = []
}

variable "log_filter_pattern" {
  description = "Filter pattern for CloudWatch Logs subscription filters. Empty string means all log events."
  type        = string
  default     = ""
}
