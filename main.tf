locals {
  s3_bucket_name = var.create_s3_bucket ? aws_s3_bucket.this[0].bucket : var.existing_s3_bucket_name
  s3_bucket_arn  = var.create_s3_bucket ? aws_s3_bucket.this[0].arn : "arn:aws:s3:::${var.existing_s3_bucket_name}"

  use_secrets_manager  = var.secret_arn != ""
  create_firehose_role = var.firehose_role_arn == ""
  firehose_role_arn    = local.create_firehose_role ? aws_iam_role.firehose[0].arn : var.firehose_role_arn
}

# ------------------------------------------------------------------------------
# Validation
# ------------------------------------------------------------------------------

locals {
  # tflint-ignore: terraform_unused_declarations
  validate_s3 = var.create_s3_bucket == false && var.existing_s3_bucket_name == "" ? tobool(
    "existing_s3_bucket_name must be set when create_s3_bucket = false"
  ) : true

  # tflint-ignore: terraform_unused_declarations
  validate_log_groups = var.create_log_subscriptions == true && length(var.log_group_names) == 0 ? tobool(
    "log_group_names must not be empty when create_log_subscriptions = true"
  ) : true

  # tflint-ignore: terraform_unused_declarations
  validate_metric_filters = var.create_metric_stream == true && length(var.include_metric_filters) == 0 ? tobool(
    "include_metric_filters must not be empty when create_metric_stream = true"
  ) : true

  # tflint-ignore: terraform_unused_declarations
  validate_exclusive = var.create_metric_stream == true && var.create_log_subscriptions == true ? tobool(
    "create_metric_stream and create_log_subscriptions cannot both be true on the same Firehose instance. Use separate module instances."
  ) : true

  # tflint-ignore: terraform_unused_declarations
  validate_auth = var.secret_arn != "" && var.firehose_endpoint_access_key != "" ? tobool(
    "secret_arn and firehose_endpoint_access_key are mutually exclusive. Use one or the other."
  ) : true
}

# ------------------------------------------------------------------------------
# S3 backup bucket
# ------------------------------------------------------------------------------

resource "aws_s3_bucket" "this" {
  count = var.create_s3_bucket ? 1 : 0

  bucket        = "${var.name_prefix}-firehose-backup"
  force_destroy = var.s3_bucket_force_destroy

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-firehose-backup"
  })
}

resource "aws_s3_bucket_public_access_block" "this" {
  count = var.create_s3_bucket ? 1 : 0

  bucket = aws_s3_bucket.this[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  count = var.create_s3_bucket ? 1 : 0

  bucket = aws_s3_bucket.this[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "this" {
  count = var.create_s3_bucket ? 1 : 0

  bucket = aws_s3_bucket.this[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

# ------------------------------------------------------------------------------
# IAM — Firehose → S3 (+ optional Secrets Manager access)
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "firehose_assume_role" {
  count = local.create_firehose_role ? 1 : 0

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["firehose.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "firehose" {
  count = local.create_firehose_role ? 1 : 0

  name               = "${var.name_prefix}-firehose-role"
  assume_role_policy = data.aws_iam_policy_document.firehose_assume_role[0].json

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-firehose-role"
  })
}

data "aws_iam_policy_document" "firehose_s3" {
  count = local.create_firehose_role ? 1 : 0

  statement {
    effect = "Allow"
    actions = [
      "s3:AbortMultipartUpload",
      "s3:GetBucketLocation",
      "s3:GetObject",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
      "s3:PutObject",
    ]
    resources = [
      local.s3_bucket_arn,
      "${local.s3_bucket_arn}/*",
    ]
  }

  dynamic "statement" {
    for_each = local.use_secrets_manager ? [1] : []
    content {
      effect    = "Allow"
      actions   = ["secretsmanager:GetSecretValue"]
      resources = [var.secret_arn]
    }
  }
}

resource "aws_iam_role_policy" "firehose_s3" {
  count = local.create_firehose_role ? 1 : 0

  name   = "${var.name_prefix}-firehose-s3-policy"
  role   = aws_iam_role.firehose[0].id
  policy = data.aws_iam_policy_document.firehose_s3[0].json
}

# ------------------------------------------------------------------------------
# Kinesis Firehose delivery stream
# ------------------------------------------------------------------------------

resource "aws_kinesis_firehose_delivery_stream" "this" {
  name        = "${var.name_prefix}-firehose"
  destination = "http_endpoint"

  http_endpoint_configuration {
    url      = var.firehose_endpoint_url
    name     = "${var.name_prefix}-endpoint"
    role_arn = local.firehose_role_arn

    access_key = local.use_secrets_manager ? null : var.firehose_endpoint_access_key

    buffering_size     = var.firehose_buffering_size
    buffering_interval = var.firehose_buffering_interval
    s3_backup_mode     = var.s3_backup_mode

    request_configuration {
      content_encoding = var.firehose_content_encoding
    }

    dynamic "secrets_manager_configuration" {
      for_each = local.use_secrets_manager ? [1] : []
      content {
        enabled    = true
        secret_arn = var.secret_arn
        role_arn   = local.firehose_role_arn
      }
    }

    s3_configuration {
      role_arn           = local.firehose_role_arn
      bucket_arn         = local.s3_bucket_arn
      prefix             = var.s3_backup_prefix
      buffering_size     = var.firehose_buffering_size
      buffering_interval = var.firehose_buffering_interval
    }
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-firehose"
  })

  depends_on = [
    aws_s3_bucket_public_access_block.this,
    aws_s3_bucket_server_side_encryption_configuration.this,
  ]
}

# ------------------------------------------------------------------------------
# IAM — CloudWatch Metric Stream → Firehose (optional)
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "metric_stream_assume_role" {
  count = var.create_metric_stream ? 1 : 0

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["streams.metrics.cloudwatch.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "metric_stream" {
  count = var.create_metric_stream ? 1 : 0

  name               = "${var.name_prefix}-stream-role"
  assume_role_policy = data.aws_iam_policy_document.metric_stream_assume_role[0].json

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-stream-role"
  })
}

data "aws_iam_policy_document" "metric_stream_firehose" {
  count = var.create_metric_stream ? 1 : 0

  statement {
    effect = "Allow"
    actions = [
      "firehose:PutRecord",
      "firehose:PutRecordBatch",
    ]
    resources = [aws_kinesis_firehose_delivery_stream.this.arn]
  }
}

resource "aws_iam_role_policy" "metric_stream_firehose" {
  count = var.create_metric_stream ? 1 : 0

  name   = "${var.name_prefix}-stream-firehose-policy"
  role   = aws_iam_role.metric_stream[0].id
  policy = data.aws_iam_policy_document.metric_stream_firehose[0].json
}

resource "aws_cloudwatch_metric_stream" "this" {
  count = var.create_metric_stream ? 1 : 0

  name          = "${var.name_prefix}-stream"
  role_arn      = aws_iam_role.metric_stream[0].arn
  firehose_arn  = aws_kinesis_firehose_delivery_stream.this.arn
  output_format = var.metric_stream_output_format

  dynamic "include_filter" {
    for_each = var.include_metric_filters
    content {
      namespace    = include_filter.key
      metric_names = include_filter.value
    }
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-stream"
  })
}

# ------------------------------------------------------------------------------
# IAM — CloudWatch Logs → Firehose (optional)
# ------------------------------------------------------------------------------

data "aws_caller_identity" "this" {}
data "aws_region" "this" {}

data "aws_iam_policy_document" "cwlogs_assume_role" {
  count = var.create_log_subscriptions ? 1 : 0

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["logs.${data.aws_region.this.name}.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:logs:${data.aws_region.this.name}:${data.aws_caller_identity.this.account_id}:*"]
    }
  }
}

resource "aws_iam_role" "cwlogs" {
  count = var.create_log_subscriptions ? 1 : 0

  name               = "${var.name_prefix}-cwlogs-firehose-role"
  assume_role_policy = data.aws_iam_policy_document.cwlogs_assume_role[0].json

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-firehose-role"
  })
}

data "aws_iam_policy_document" "cwlogs_firehose" {
  count = var.create_log_subscriptions ? 1 : 0

  statement {
    effect = "Allow"
    actions = [
      "firehose:PutRecord",
      "firehose:PutRecordBatch",
    ]
    resources = [aws_kinesis_firehose_delivery_stream.this.arn]
  }
}

resource "aws_iam_role_policy" "cwlogs_firehose" {
  count = var.create_log_subscriptions ? 1 : 0

  name   = "${var.name_prefix}-firehose-policy"
  role   = aws_iam_role.cwlogs[0].id
  policy = data.aws_iam_policy_document.cwlogs_firehose[0].json
}

resource "aws_cloudwatch_log_subscription_filter" "this" {
  for_each = var.create_log_subscriptions ? toset(var.log_group_names) : toset([])

  name            = "${var.name_prefix}-nr-subscription"
  log_group_name  = each.value
  filter_pattern  = var.log_filter_pattern
  destination_arn = aws_kinesis_firehose_delivery_stream.this.arn
  role_arn        = aws_iam_role.cwlogs[0].arn

  depends_on = [aws_iam_role_policy.cwlogs_firehose]
}
