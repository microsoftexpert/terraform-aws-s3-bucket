###############################################################################
# Primary outputs (id + arn)
###############################################################################

output "id" {
 description = "The S3 bucket id (the bucket name)."
 value = aws_s3_bucket.this.id
}

output "arn" {
 description = <<EOT
The ARN of the S3 bucket (cross-resource reference type: arn:aws:s3:::<name> —
no region or account segment). Consumed by IAM policies, CloudTrail/Config
delivery, KMS key policies, replication destinations, and notification grants.
EOT
 value = aws_s3_bucket.this.arn
}

output "bucket" {
 description = "The name of the S3 bucket. Use in CLI and policy resource references."
 value = aws_s3_bucket.this.bucket
}

###############################################################################
# Addressing (DNS / origin)
###############################################################################

output "bucket_domain_name" {
 description = "Bucket domain name (<name>.s3.amazonaws.com). Usable as a (non-regional) CloudFront origin."
 value = aws_s3_bucket.this.bucket_domain_name
}

output "bucket_regional_domain_name" {
 description = "Region-specific bucket domain name (<name>.s3.<region>.amazonaws.com). The recommended CloudFront origin domain."
 value = aws_s3_bucket.this.bucket_regional_domain_name
}

output "hosted_zone_id" {
 description = "Route 53 hosted zone id for this bucket's Region. Consumed by Route 53 alias records pointing at the bucket."
 value = aws_s3_bucket.this.hosted_zone_id
}

output "region" {
 description = "The AWS Region this bucket resides in."
 value = aws_s3_bucket.this.region
}

###############################################################################
# Configuration state (handy for wiring / verification)
###############################################################################

output "versioning_status" {
 description = "The bucket's versioning status (Enabled or Suspended)."
 value = var.versioning_status
}

output "sse_algorithm" {
 description = "The resolved server-side encryption algorithm applied to the bucket (AES256, aws:kms, or aws:kms:dsse)."
 value = local.sse_algorithm
}

output "bucket_policy_json" {
 description = "The merged bucket policy JSON managed by the module (TLS-only deny plus any caller statements); null when no policy is managed."
 value = try(aws_s3_bucket_policy.this["this"].policy, null)
}

output "lifecycle_rule_ids" {
 description = "Ids of the managed lifecycle rules (the lifecycle_rules map keys)."
 value = keys(var.lifecycle_rules)
}

output "replication_rule_ids" {
 description = "Ids of the managed replication rules, or [] when replication is not configured."
 value = var.replication != null ? keys(var.replication.rules): []
}

output "intelligent_tiering_names" {
 description = "Names of the managed Intelligent-Tiering archive configurations."
 value = keys(var.intelligent_tiering)
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the bucket, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_s3_bucket.this.tags_all
}
