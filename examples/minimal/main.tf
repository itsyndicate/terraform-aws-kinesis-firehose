# Minimal example — bare Firehose with S3 backup only
# No metric stream, no log subscriptions

module "firehose" {
  source = "../../"

  name_prefix                  = "myapp-prod-use1"
  firehose_endpoint_url        = "https://aws-api.newrelic.com/firehose/v1"
  firehose_endpoint_access_key = var.newrelic_license_key
}

variable "newrelic_license_key" {
  description = "New Relic Ingest License Key"
  type        = string
  sensitive   = true
}

output "firehose_arn" {
  value = module.firehose.firehose_arn
}
