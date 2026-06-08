# terraform-aws-kinesis-firehose

Terraform module that creates a **Kinesis Data Firehose** delivery stream with an HTTP endpoint destination, an S3 bucket for failed-delivery backup, and the required IAM roles.

Optionally enables:
- **CloudWatch Metric Stream** → Firehose (for metrics delivery, e.g. to New Relic)
- **CloudWatch Logs Subscription Filters** → Firehose (for log delivery)

> **Note:** `create_metric_stream` and `create_log_subscriptions` are mutually exclusive on the same module instance. Use two separate instances (one for metrics, one for logs) as shown in the complete example.

---

## Usage

### Minimal — bare Firehose

```hcl
module "firehose" {
  source = "github.com/itsyndicate/terraform-aws-kinesis-firehose"

  name_prefix                  = "myapp-prod-use1"
  firehose_endpoint_url        = "https://aws-api.newrelic.com/firehose/v1"
  firehose_endpoint_access_key = var.newrelic_license_key
}
```

### With Secrets Manager (recommended)

```hcl
module "firehose" {
  source = "github.com/itsyndicate/terraform-aws-kinesis-firehose"

  name_prefix           = "myapp-prod-use1"
  firehose_endpoint_url = "https://aws-api.newrelic.com/firehose/v1"
  secret_arn            = aws_secretsmanager_secret.nr_license.arn
}
```

The secret must be a JSON object in the format `{ "api_key": "<your-key>" }`.

### With CloudWatch Metric Stream

```hcl
module "firehose_metrics" {
  source = "github.com/itsyndicate/terraform-aws-kinesis-firehose"

  name_prefix           = "myapp-prod-use1-metrics"
  firehose_endpoint_url = "https://aws-api.newrelic.com/cloudwatch-metrics/v1"
  secret_arn            = aws_secretsmanager_secret.nr_license.arn

  create_metric_stream        = true
  metric_stream_output_format = "opentelemetry1.0"
  include_metric_filters = {
    "AWS/ECS"            = ["CPUUtilization", "MemoryUtilization"]
    "AWS/RDS"            = ["DatabaseConnections", "FreeStorageSpace"]
    "AWS/ApplicationELB" = ["RequestCount", "TargetResponseTime"]
    "AWS/CloudFront"     = []  # empty list = all metrics in namespace
  }
}
```

### With CloudWatch Logs subscriptions

```hcl
module "firehose_logs" {
  source = "github.com/itsyndicate/terraform-aws-kinesis-firehose"

  name_prefix           = "myapp-prod-use1-logs"
  firehose_endpoint_url = "https://aws-api.newrelic.com/firehose/v1"
  secret_arn            = aws_secretsmanager_secret.nr_license.arn

  create_log_subscriptions = true
  log_group_names = [
    "/aws/ecs/myapp-prod-use1-backend",
    "/aws/cloudfront/myapp-prod-use1-cloudfront",
    "/aws/rds/instance/myapp-prod-use1-rds/postgresql",
  ]
}
```

### Using an existing S3 bucket

```hcl
module "firehose" {
  source = "github.com/itsyndicate/terraform-aws-kinesis-firehose"

  name_prefix           = "myapp-prod-use1"
  firehose_endpoint_url = "https://aws-api.newrelic.com/firehose/v1"
  secret_arn            = aws_secretsmanager_secret.nr_license.arn

  create_s3_bucket        = false
  existing_s3_bucket_name = "my-existing-backup-bucket"
}
```

---

## New Relic endpoint URLs

| Data type | Region | URL |
|-----------|--------|-----|
| Logs & Events | US | `https://aws-api.newrelic.com/firehose/v1` |
| Logs & Events | EU | `https://aws-api.eu.newrelic.com/firehose/v1` |
| Metrics | US | `https://aws-api.newrelic.com/cloudwatch-metrics/v1` |
| Metrics | EU | `https://aws-api.eu.newrelic.com/cloudwatch-metrics/v1` |

---

## Resources created

| Resource | Always | Conditional |
|----------|:------:|:-----------:|
| `aws_kinesis_firehose_delivery_stream` | ✅ | |
| `aws_iam_role` + policy (Firehose → S3) | ✅ | skipped if `firehose_role_arn` is set |
| `aws_s3_bucket` + public access block + SSE + versioning | | `create_s3_bucket = true` |
| `aws_iam_role` + policy (Metric Stream → Firehose) | | `create_metric_stream = true` |
| `aws_cloudwatch_metric_stream` | | `create_metric_stream = true` |
| `aws_iam_role` + policy (CW Logs → Firehose) | | `create_log_subscriptions = true` |
| `aws_cloudwatch_log_subscription_filter` (per log group) | | `create_log_subscriptions = true` |

---

## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.3 |
| aws | ~> 5.0 |

---

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `name_prefix` | Prefix for all resource names (e.g. `myapp-prod-use1`) | `string` | — | ✅ |
| `firehose_endpoint_url` | HTTP endpoint URL for delivery | `string` | — | ✅ |
| `firehose_endpoint_access_key` | Plain-text access key for the endpoint. Mutually exclusive with `secret_arn`. | `string` | `""` | |
| `secret_arn` | ARN of a Secrets Manager secret `{ "api_key": "..." }`. Mutually exclusive with `firehose_endpoint_access_key`. | `string` | `""` | |
| `firehose_role_arn` | ARN of an existing IAM role for Firehose. If set, no role is created. | `string` | `""` | |
| `firehose_buffering_size` | Buffer size in MB before flushing (1–128) | `number` | `5` | |
| `firehose_buffering_interval` | Buffer interval in seconds before flushing (60–900) | `number` | `300` | |
| `firehose_content_encoding` | Payload encoding: `GZIP` or `NONE` | `string` | `"GZIP"` | |
| `create_s3_bucket` | Create a new S3 bucket for failed-delivery backup | `bool` | `true` | |
| `existing_s3_bucket_name` | Name of an existing S3 bucket. Required when `create_s3_bucket = false`. | `string` | `""` | |
| `s3_backup_prefix` | S3 key prefix for backup objects | `string` | `"firehose-backup/"` | |
| `s3_backup_mode` | `FailedDataOnly` or `AllData` | `string` | `"FailedDataOnly"` | |
| `s3_bucket_force_destroy` | Force-delete the S3 bucket on destroy even if non-empty | `bool` | `false` | |
| `create_metric_stream` | Create a CloudWatch Metric Stream pointing to this Firehose | `bool` | `false` | |
| `include_metric_filters` | Map of CloudWatch namespace → list of metric names to stream | `map(list(string))` | `{}` | |
| `metric_stream_output_format` | Output format: `opentelemetry1.0`, `opentelemetry0.7`, or `json` | `string` | `"opentelemetry1.0"` | |
| `create_log_subscriptions` | Create CloudWatch Logs subscription filters pointing to this Firehose | `bool` | `false` | |
| `log_group_names` | Log group names to subscribe. Required when `create_log_subscriptions = true`. | `list(string)` | `[]` | |
| `log_filter_pattern` | CW Logs filter pattern. Empty string = all events. | `string` | `""` | |
| `tags` | Tags applied to all resources | `map(string)` | `{}` | |

---

## Outputs

| Name | Description |
|------|-------------|
| `firehose_arn` | ARN of the Firehose delivery stream |
| `firehose_name` | Name of the Firehose delivery stream |
| `firehose_iam_role_arn` | ARN of the Firehose IAM role (empty if external role was provided) |
| `firehose_iam_role_name` | Name of the Firehose IAM role (empty if external role was provided) |
| `s3_bucket_id` | ID (name) of the S3 backup bucket |
| `s3_bucket_arn` | ARN of the S3 backup bucket |
| `metric_stream_arn` | ARN of the CloudWatch Metric Stream (empty if not created) |
| `metric_stream_name` | Name of the CloudWatch Metric Stream (empty if not created) |
| `metric_stream_iam_role_arn` | ARN of the Metric Stream IAM role (empty if not created) |
| `log_subscription_filter_names` | Map of log group name → subscription filter name (empty if not created) |
| `cwlogs_iam_role_arn` | ARN of the CW Logs IAM role (empty if not created) |