###############################################################################
# Local derivations
#
# - sse_algorithm resolves the encryption mode: explicit override, else SSE-KMS
# when a CMK is supplied, else SSE-S3 (AES256). Encryption is never off.
# - The bucket policy merges the secure TLS-only deny statement with any
# caller-supplied statements into a single managed policy.
# - lifecycle_rules pre-computes each rule's filter "shape" (how many predicates
# are set) so main.tf can render the correct provider form: a single predicate
# goes directly on the filter, two or more (or >1 tag) must be wrapped in `and`,
# and none yields an empty filter that matches all objects.
###############################################################################

locals {
 # Encryption mode: caller override → KMS when a CMK is set → SSE-S3.
 sse_algorithm = coalesce(var.sse_algorithm, var.kms_key_arn != null ? "aws:kms": "AES256")
 sse_kms_key_arn = contains(["aws:kms", "aws:kms:dsse"], local.sse_algorithm) ? var.kms_key_arn: null

 # TLS-only deny (secure default) merged with any caller statements. The bucket
 # ARN (and /* object ARN) is the resource's computed arn.
 tls_statements = var.enforce_tls ? [{
 Sid = "DenyNonSecureTransport"
 Effect = "Deny"
 Principal = "*"
 Action = "s3:*"
 Resource = [
 aws_s3_bucket.this.arn,
 "${aws_s3_bucket.this.arn}/*",
 ]
 Condition = { Bool = { "aws:SecureTransport" = "false" } }
 }]: []

 custom_statements = var.policy == null ? []: (can(tolist(jsondecode(var.policy).Statement)) ? tolist(jsondecode(var.policy).Statement): [jsondecode(var.policy).Statement])

 policy_statements = concat(local.tls_statements, local.custom_statements)
 create_policy = local.create_policy_flag

 # create_policy is computed from variables alone (not the bucket ARN) so it is
 # known at plan time and safe for for_each.
 create_policy_flag = var.enforce_tls || var.policy != null

 # ACL only renders when object ownership permits ACLs.
 create_acl = var.acl != null && var.object_ownership != "BucketOwnerEnforced"

 # Pre-compute lifecycle filter predicate count (drives direct vs. `and` shape).
 lifecycle_rules = {
 for k, r in var.lifecycle_rules: k => merge(r, {
 filter_condition_count = ((try(r.filter.prefix, null) != null ? 1: 0) +
 (try(r.filter.object_size_greater_than, null) != null ? 1: 0) +
 (try(r.filter.object_size_less_than, null) != null ? 1: 0) +
 try(length(r.filter.tags), 0))
 })
 }
}

###############################################################################
# S3 bucket (keystone)
#
# Secure baseline is applied by the split configuration resources below:
# encrypted, versioned, all public access blocked, ACLs disabled, TLS-only.
# bucket / bucket_prefix and object_lock_enabled are FORCE-NEW.
###############################################################################

resource "aws_s3_bucket" "this" {
 bucket = var.bucket
 bucket_prefix = var.bucket_prefix
 force_destroy = var.force_destroy

 object_lock_enabled = var.object_lock_enabled

 tags = var.tags
}

###############################################################################
# Object ownership — BucketOwnerEnforced by default (ACLs disabled)
###############################################################################

resource "aws_s3_bucket_ownership_controls" "this" {
 bucket = aws_s3_bucket.this.id

 rule {
 object_ownership = var.object_ownership
 }
}

###############################################################################
# Block Public Access — all four flags on by default
###############################################################################

resource "aws_s3_bucket_public_access_block" "this" {
 bucket = aws_s3_bucket.this.id

 block_public_acls = var.public_access_block.block_public_acls
 block_public_policy = var.public_access_block.block_public_policy
 ignore_public_acls = var.public_access_block.ignore_public_acls
 restrict_public_buckets = var.public_access_block.restrict_public_buckets
}

###############################################################################
# Versioning — Enabled by default
###############################################################################

resource "aws_s3_bucket_versioning" "this" {
 bucket = aws_s3_bucket.this.id

 versioning_configuration {
 status = var.versioning_status
 mfa_delete = var.versioning_mfa_delete
 }
}

###############################################################################
# Server-side encryption — on by default (SSE-S3, or SSE-KMS with a CMK)
###############################################################################

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
 bucket = aws_s3_bucket.this.id

 rule {
 apply_server_side_encryption_by_default {
 sse_algorithm = local.sse_algorithm
 kms_master_key_id = local.sse_kms_key_arn
 }
 bucket_key_enabled = var.bucket_key_enabled
 }
}

###############################################################################
# Canned ACL (optional)
#
# Only materializes when ownership is relaxed away from BucketOwnerEnforced and an
# acl is supplied. Depends on ownership controls settling first.
###############################################################################

resource "aws_s3_bucket_acl" "this" {
 for_each = local.create_acl ? { this = true }: {}

 bucket = aws_s3_bucket.this.id
 acl = var.acl

 depends_on = [aws_s3_bucket_ownership_controls.this]
}

###############################################################################
# Bucket policy (TLS-only deny + optional caller statements)
###############################################################################

resource "aws_s3_bucket_policy" "this" {
 for_each = local.create_policy ? { this = true }: {}

 bucket = aws_s3_bucket.this.id
 policy = jsonencode({
 Version = "2012-10-17"
 Statement = local.policy_statements
 })

 depends_on = [aws_s3_bucket_public_access_block.this]
}

###############################################################################
# Access logging (optional)
###############################################################################

resource "aws_s3_bucket_logging" "this" {
 for_each = var.logging != null ? { this = var.logging }: {}

 bucket = aws_s3_bucket.this.id
 target_bucket = each.value.target_bucket
 target_prefix = each.value.target_prefix

 dynamic "target_object_key_format" {
 for_each = try(each.value.target_object_key_format, null) != null ? [each.value.target_object_key_format]: []
 content {
 dynamic "partitioned_prefix" {
 for_each = try(target_object_key_format.value.partitioned_prefix, null) != null ? [target_object_key_format.value.partitioned_prefix]: []
 content {
 partition_date_source = partitioned_prefix.value.partition_date_source
 }
 }
 dynamic "simple_prefix" {
 for_each = try(target_object_key_format.value.simple_prefix, false) ? [1]: []
 content {}
 }
 }
 }
}

###############################################################################
# Lifecycle configuration (optional)
#
# One lifecycle configuration per bucket. The filter shape (direct predicate vs.
# `and` wrapper vs. empty) is derived from filter_condition_count in locals.
###############################################################################

resource "aws_s3_bucket_lifecycle_configuration" "this" {
 for_each = length(var.lifecycle_rules) > 0 ? { this = true }: {}

 bucket = aws_s3_bucket.this.id
 transition_default_minimum_object_size = var.transition_default_minimum_object_size

 dynamic "rule" {
 for_each = local.lifecycle_rules
 content {
 id = rule.key
 status = rule.value.status

 filter {
 prefix = rule.value.filter_condition_count == 1 ? try(rule.value.filter.prefix, null): null
 object_size_greater_than = rule.value.filter_condition_count == 1 ? try(rule.value.filter.object_size_greater_than, null): null
 object_size_less_than = rule.value.filter_condition_count == 1 ? try(rule.value.filter.object_size_less_than, null): null

 dynamic "tag" {
 for_each = (rule.value.filter_condition_count == 1 && try(length(rule.value.filter.tags), 0) == 1) ? rule.value.filter.tags: {}
 content {
 key = tag.key
 value = tag.value
 }
 }

 dynamic "and" {
 for_each = rule.value.filter_condition_count >= 2 ? [rule.value.filter]: []
 content {
 prefix = try(and.value.prefix, null)
 object_size_greater_than = try(and.value.object_size_greater_than, null)
 object_size_less_than = try(and.value.object_size_less_than, null)
 tags = try(length(and.value.tags), 0) > 0 ? and.value.tags: null
 }
 }
 }

 dynamic "abort_incomplete_multipart_upload" {
 for_each = try(rule.value.abort_incomplete_multipart_upload_days, null) != null ? [rule.value.abort_incomplete_multipart_upload_days]: []
 content {
 days_after_initiation = abort_incomplete_multipart_upload.value
 }
 }

 dynamic "expiration" {
 for_each = try(rule.value.expiration, null) != null ? [rule.value.expiration]: []
 content {
 days = try(expiration.value.days, null)
 date = try(expiration.value.date, null)
 expired_object_delete_marker = try(expiration.value.expired_object_delete_marker, null)
 }
 }

 dynamic "transition" {
 for_each = try(rule.value.transitions, [])
 content {
 days = try(transition.value.days, null)
 date = try(transition.value.date, null)
 storage_class = transition.value.storage_class
 }
 }

 dynamic "noncurrent_version_expiration" {
 for_each = try(rule.value.noncurrent_version_expiration, null) != null ? [rule.value.noncurrent_version_expiration]: []
 content {
 noncurrent_days = noncurrent_version_expiration.value.noncurrent_days
 newer_noncurrent_versions = try(noncurrent_version_expiration.value.newer_noncurrent_versions, null)
 }
 }

 dynamic "noncurrent_version_transition" {
 for_each = try(rule.value.noncurrent_version_transitions, [])
 content {
 noncurrent_days = noncurrent_version_transition.value.noncurrent_days
 newer_noncurrent_versions = try(noncurrent_version_transition.value.newer_noncurrent_versions, null)
 storage_class = noncurrent_version_transition.value.storage_class
 }
 }
 }
 }

 depends_on = [aws_s3_bucket_versioning.this]
}

###############################################################################
# CORS configuration (optional)
###############################################################################

resource "aws_s3_bucket_cors_configuration" "this" {
 for_each = length(var.cors_rules) > 0 ? { this = true }: {}

 bucket = aws_s3_bucket.this.id

 dynamic "cors_rule" {
 for_each = var.cors_rules
 content {
 id = try(cors_rule.value.id, null)
 allowed_methods = cors_rule.value.allowed_methods
 allowed_origins = cors_rule.value.allowed_origins
 allowed_headers = try(cors_rule.value.allowed_headers, null)
 expose_headers = try(cors_rule.value.expose_headers, null)
 max_age_seconds = try(cors_rule.value.max_age_seconds, null)
 }
 }
}

###############################################################################
# Static website configuration (optional)
###############################################################################

resource "aws_s3_bucket_website_configuration" "this" {
 for_each = var.website != null ? { this = var.website }: {}

 bucket = aws_s3_bucket.this.id

 dynamic "index_document" {
 for_each = try(each.value.index_document, null) != null ? [each.value.index_document]: []
 content {
 suffix = index_document.value
 }
 }

 dynamic "error_document" {
 for_each = try(each.value.error_document, null) != null ? [each.value.error_document]: []
 content {
 key = error_document.value
 }
 }

 dynamic "redirect_all_requests_to" {
 for_each = try(each.value.redirect_all_requests_to, null) != null ? [each.value.redirect_all_requests_to]: []
 content {
 host_name = redirect_all_requests_to.value.host_name
 protocol = try(redirect_all_requests_to.value.protocol, null)
 }
 }

 dynamic "routing_rule" {
 for_each = try(each.value.routing_rules, [])
 content {
 dynamic "condition" {
 for_each = try(routing_rule.value.condition, null) != null ? [routing_rule.value.condition]: []
 content {
 http_error_code_returned_equals = try(condition.value.http_error_code_returned_equals, null)
 key_prefix_equals = try(condition.value.key_prefix_equals, null)
 }
 }
 redirect {
 host_name = try(routing_rule.value.redirect.host_name, null)
 http_redirect_code = try(routing_rule.value.redirect.http_redirect_code, null)
 protocol = try(routing_rule.value.redirect.protocol, null)
 replace_key_prefix_with = try(routing_rule.value.redirect.replace_key_prefix_with, null)
 replace_key_with = try(routing_rule.value.redirect.replace_key_with, null)
 }
 }
 }
}

###############################################################################
# Event notifications (optional)
#
# Targets (Lambda / SQS / SNS) are referenced by ARN; their resource policies
# must allow s3.amazonaws.com to invoke/publish.
###############################################################################

resource "aws_s3_bucket_notification" "this" {
 for_each = var.notification != null ? { this = var.notification }: {}

 bucket = aws_s3_bucket.this.id
 eventbridge = each.value.eventbridge

 dynamic "lambda_function" {
 for_each = each.value.lambda_functions
 content {
 id = try(lambda_function.value.id, null)
 lambda_function_arn = lambda_function.value.lambda_function_arn
 events = lambda_function.value.events
 filter_prefix = try(lambda_function.value.filter_prefix, null)
 filter_suffix = try(lambda_function.value.filter_suffix, null)
 }
 }

 dynamic "queue" {
 for_each = each.value.queues
 content {
 id = try(queue.value.id, null)
 queue_arn = queue.value.queue_arn
 events = queue.value.events
 filter_prefix = try(queue.value.filter_prefix, null)
 filter_suffix = try(queue.value.filter_suffix, null)
 }
 }

 dynamic "topic" {
 for_each = each.value.topics
 content {
 id = try(topic.value.id, null)
 topic_arn = topic.value.topic_arn
 events = topic.value.events
 filter_prefix = try(topic.value.filter_prefix, null)
 filter_suffix = try(topic.value.filter_suffix, null)
 }
 }
}

###############################################################################
# Replication configuration (optional) — requires versioning Enabled
###############################################################################

resource "aws_s3_bucket_replication_configuration" "this" {
 for_each = var.replication != null ? { this = var.replication }: {}

 bucket = aws_s3_bucket.this.id
 role = each.value.role_arn
 token = try(each.value.token, null)

 dynamic "rule" {
 for_each = each.value.rules
 content {
 id = rule.key
 status = rule.value.status
 priority = try(rule.value.priority, null)

 delete_marker_replication {
 status = rule.value.delete_marker_replication ? "Enabled": "Disabled"
 }

 filter {
 prefix = (try(rule.value.filter.prefix, null) != null && try(length(rule.value.filter.tags), 0) == 0) ? rule.value.filter.prefix: null

 dynamic "tag" {
 for_each = (try(length(rule.value.filter.tags), 0) == 1 && try(rule.value.filter.prefix, null) == null) ? rule.value.filter.tags: {}
 content {
 key = tag.key
 value = tag.value
 }
 }

 dynamic "and" {
 for_each = ((try(rule.value.filter.prefix, null) != null ? 1: 0) + try(length(rule.value.filter.tags), 0)) >= 2 ? [rule.value.filter]: []
 content {
 prefix = try(and.value.prefix, null)
 tags = try(length(and.value.tags), 0) > 0 ? and.value.tags: null
 }
 }
 }

 dynamic "source_selection_criteria" {
 for_each = try(rule.value.source_selection_criteria, null) != null ? [rule.value.source_selection_criteria]: []
 content {
 dynamic "sse_kms_encrypted_objects" {
 for_each = try(source_selection_criteria.value.sse_kms_encrypted_objects, null) != null ? [source_selection_criteria.value.sse_kms_encrypted_objects]: []
 content {
 status = sse_kms_encrypted_objects.value ? "Enabled": "Disabled"
 }
 }
 dynamic "replica_modifications" {
 for_each = try(source_selection_criteria.value.replica_modifications, null) != null ? [source_selection_criteria.value.replica_modifications]: []
 content {
 status = replica_modifications.value ? "Enabled": "Disabled"
 }
 }
 }
 }

 destination {
 bucket = rule.value.destination.bucket_arn
 storage_class = try(rule.value.destination.storage_class, null)
 account = try(rule.value.destination.account, null)

 dynamic "encryption_configuration" {
 for_each = try(rule.value.destination.replica_kms_key_id, null) != null ? [rule.value.destination.replica_kms_key_id]: []
 content {
 replica_kms_key_id = encryption_configuration.value
 }
 }

 dynamic "access_control_translation" {
 for_each = try(rule.value.destination.access_control_translation_owner, null) != null ? [rule.value.destination.access_control_translation_owner]: []
 content {
 owner = access_control_translation.value
 }
 }

 dynamic "metrics" {
 for_each = try(rule.value.destination.metrics, null) != null ? [rule.value.destination.metrics]: []
 content {
 status = metrics.value.status
 dynamic "event_threshold" {
 for_each = try(metrics.value.event_threshold_minutes, null) != null ? [metrics.value.event_threshold_minutes]: []
 content {
 minutes = event_threshold.value
 }
 }
 }
 }

 dynamic "replication_time" {
 for_each = try(rule.value.destination.replication_time, null) != null ? [rule.value.destination.replication_time]: []
 content {
 status = replication_time.value.status
 time {
 minutes = replication_time.value.minutes
 }
 }
 }
 }
 }
 }

 depends_on = [aws_s3_bucket_versioning.this]
}

###############################################################################
# Intelligent-Tiering archive configurations (optional)
###############################################################################

resource "aws_s3_bucket_intelligent_tiering_configuration" "this" {
 for_each = var.intelligent_tiering

 bucket = aws_s3_bucket.this.id
 name = each.key
 status = each.value.status

 dynamic "filter" {
 for_each = try(each.value.filter, null) != null ? [each.value.filter]: []
 content {
 prefix = try(filter.value.prefix, null)
 tags = try(filter.value.tags, null)
 }
 }

 dynamic "tiering" {
 for_each = each.value.tierings
 content {
 access_tier = tiering.value.access_tier
 days = tiering.value.days
 }
 }
}
