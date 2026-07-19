###############################################################################
# Identity
###############################################################################

variable "bucket" {
 description = <<EOT
Name of the S3 bucket. FORCE-NEW — changing it destroys and recreates the bucket
(which must be empty first). Names are GLOBALLY unique across all AWS accounts
and must be lowercase, DNS-compliant (3-63 chars). Mutually exclusive with
bucket_prefix. Leave null to let either bucket_prefix or the provider generate a
unique name.
EOT
 type = string
 default = null

 validation {
 condition = !(var.bucket != null && var.bucket_prefix != null)
 error_message = "Set at most one of bucket or bucket_prefix; they are mutually exclusive."
 }

 validation {
 condition = var.bucket == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", coalesce(var.bucket, "xx")))
 error_message = "bucket must be 3-63 lowercase, DNS-compliant characters (letters, numbers, '.', '-'), starting and ending alphanumeric."
 }
}

variable "bucket_prefix" {
 description = <<EOT
Creates a unique bucket name beginning with this prefix. FORCE-NEW. Conflicts
with bucket. Prefer bucket_prefix for generated/ephemeral buckets so plans never
collide on a hard-coded global name. The provider appends a unique suffix; the
total length must stay within 63 characters.
EOT
 type = string
 default = null
}

###############################################################################
# Bucket-level options
###############################################################################

variable "force_destroy" {
 description = <<EOT
Whether to allow Terraform to delete a NON-EMPTY bucket (all objects and versions
are removed first). SECURE DEFAULT: false — a destroy fails loudly rather than
silently deleting data. Set true only for ephemeral/scratch buckets where data
loss on destroy is acceptable.
EOT
 type = bool
 default = false
}

variable "object_lock_enabled" {
 description = <<EOT
Whether to enable S3 Object Lock (WORM) on the bucket. FORCE-NEW — can only be set
at creation, and enabling it forces versioning on permanently. Off by default;
enable for compliance/immutability use cases (SEC 17a-4, legal hold). The Object
Lock retention rule itself is configured outside this module
(aws_s3_bucket_object_lock_configuration).
EOT
 type = bool
 default = false
}

###############################################################################
# Versioning (secure default: Enabled)
###############################################################################

variable "versioning_status" {
 description = <<EOT
Versioning state of the bucket. SECURE DEFAULT: "Enabled" so overwritten/deleted
objects remain recoverable (and replication and most data-protection features
require it). Opt out with "Suspended" only with a documented exception. Note: a
bucket can never be returned to the unversioned state once versioning is enabled.
EOT
 type = string
 default = "Enabled"

 validation {
 condition = contains(["Enabled", "Suspended"], var.versioning_status)
 error_message = "versioning_status must be \"Enabled\" or \"Suspended\"."
 }
}

variable "versioning_mfa_delete" {
 description = <<EOT
MFA-delete state for the bucket: "Enabled" or "Disabled" (null = leave unset,
the AWS default of Disabled). When enabled, permanently deleting an object
version or changing versioning state requires an MFA token. Can only be toggled
by the bucket owner (root account) using the CLI/API with an MFA device, so it is
typically left unset in Terraform-managed pipelines.
EOT
 type = string
 default = null

 validation {
 condition = var.versioning_mfa_delete == null || contains(["Enabled", "Disabled"], coalesce(var.versioning_mfa_delete, "x"))
 error_message = "versioning_mfa_delete must be \"Enabled\", \"Disabled\", or null."
 }
}

###############################################################################
# Encryption at rest (secure default: SSE on)
###############################################################################

variable "kms_key_arn" {
 description = <<EOT
ARN of a customer-managed KMS key (CMK) for SSE-KMS encryption at rest. Null
(default) uses SSE-S3 (Amazon S3-managed keys, AES256) unless sse_algorithm is
overridden. Wire from tf_mod_aws_kms (arn). When set, sse_algorithm defaults to
"aws:kms" and the key policy must allow the bucket's principals to use the key
(kms:GenerateDataKey / kms:Decrypt).
EOT
 type = string
 default = null

 validation {
 condition = var.kms_key_arn == null || can(regex("^arn:aws[a-zA-Z-]*:kms:", coalesce(var.kms_key_arn, "x")))
 error_message = "kms_key_arn must be a KMS key ARN (arn:aws:kms:...) or null."
 }
}

variable "sse_algorithm" {
 description = <<EOT
Server-side encryption algorithm. Null (default) resolves automatically: "aws:kms"
when kms_key_arn is set, otherwise "AES256" (SSE-S3). Override explicitly to force
a mode — "AES256" (SSE-S3), "aws:kms" (SSE-KMS), or "aws:kms:dsse" (dual-layer
SSE-KMS). Encryption is always on; there is no plaintext option.
EOT
 type = string
 default = null

 validation {
 condition = var.sse_algorithm == null || contains(["AES256", "aws:kms", "aws:kms:dsse"], coalesce(var.sse_algorithm, "x"))
 error_message = "sse_algorithm must be \"AES256\", \"aws:kms\", \"aws:kms:dsse\", or null."
 }
}

variable "bucket_key_enabled" {
 description = <<EOT
Whether to use an S3 Bucket Key for SSE-KMS, which lowers KMS request costs by
reducing calls to KMS for object encryption. Defaults to true (recommended for
SSE-KMS). Has no effect for SSE-S3 (AES256).
EOT
 type = bool
 default = true
}

###############################################################################
# Public access & ownership (secure defaults)
###############################################################################

variable "public_access_block" {
 description = <<EOT
S3 Block Public Access settings. SECURE DEFAULT: all four flags true, so the
bucket cannot be made public via ACLs or bucket policy. Relaxing any flag is a
documented exception — required only for genuinely public assets (e.g. a static
website / CloudFront origin) and should be paired with a tightly-scoped policy.

 - block_public_acls: reject PUT requests with public ACLs (default true).
 - block_public_policy: reject bucket policies that grant public access (default true).
 - ignore_public_acls: ignore any public ACLs on the bucket/objects (default true).
 - restrict_public_buckets: restrict access to the bucket to principals within
 this account / authorized services (default true).
EOT
 type = object({
 block_public_acls = optional(bool, true)
 block_public_policy = optional(bool, true)
 ignore_public_acls = optional(bool, true)
 restrict_public_buckets = optional(bool, true)
 })
 default = {}
}

variable "object_ownership" {
 description = <<EOT
Object Ownership setting controlling ACL behavior. SECURE DEFAULT:
"BucketOwnerEnforced" — ACLs are DISABLED and the bucket owner automatically owns
every object (the AWS-recommended posture). Relax to "BucketOwnerPreferred" or
"ObjectWriter" only when a workload genuinely requires ACLs; doing so is what
allows the optional acl variable to take effect.
EOT
 type = string
 default = "BucketOwnerEnforced"

 validation {
 condition = contains(["BucketOwnerEnforced", "BucketOwnerPreferred", "ObjectWriter"], var.object_ownership)
 error_message = "object_ownership must be BucketOwnerEnforced, BucketOwnerPreferred, or ObjectWriter."
 }
}

variable "acl" {
 description = <<EOT
Canned ACL to apply to the bucket. Null (default) means no ACL is managed — the
correct choice under the default BucketOwnerEnforced ownership, where ACLs are
disabled. Only takes effect when object_ownership is relaxed away from
BucketOwnerEnforced; otherwise it is ignored (the acl resource is not rendered).
EOT
 type = string
 default = null

 validation {
 condition = var.acl == null || contains(["private", "public-read", "public-read-write", "aws-exec-read", "authenticated-read", "log-delivery-write"], coalesce(var.acl, "x"))
 error_message = "acl must be a valid canned ACL (e.g. private, public-read, log-delivery-write) or null."
 }
}

###############################################################################
# Transport security & bucket policy (secure default: TLS-only)
###############################################################################

variable "enforce_tls" {
 description = <<EOT
Whether to attach a bucket policy statement denying all requests made without TLS
(aws:SecureTransport = false). SECURE DEFAULT: true — in-transit encryption is
mandatory for PII/privacy-regulation data. Disabling it is discouraged. The generated deny
statement is merged with any caller-supplied statements in var.policy.
EOT
 type = bool
 default = true
}

variable "policy" {
 description = <<EOT
Optional additional bucket policy as a JSON-encoded string. Its Statement(s) are
MERGED with the secure TLS-only deny statement (when enforce_tls is true) into a
single managed aws_s3_bucket_policy. Build it with jsonencode() or the
aws_iam_policy_document data source. Leave null to manage only the TLS statement
(or no policy at all when enforce_tls is false). Note: block_public_policy in the
public_access_block will reject any statement S3 deems "public".
EOT
 type = string
 default = null

 validation {
 condition = var.policy == null || can(jsondecode(var.policy))
 error_message = "policy must be a valid JSON-encoded IAM policy document or null."
 }

 validation {
 condition = var.policy == null || can(jsondecode(var.policy).Statement)
 error_message = "policy must contain a Statement element."
 }
}

###############################################################################
# Access logging (optional)
###############################################################################

variable "logging" {
 description = <<EOT
Server access logging configuration. Null (default) disables it. When set, S3
delivers access logs to a target log-archive bucket (which must grant S3 log
delivery permission). Wire target_bucket from another tf_mod_aws_s3_bucket acting
as the log archive.

 - target_bucket: id of the destination log bucket (required).
 - target_prefix: key prefix for log objects (default "log/").
 - target_object_key_format: optional log object key layout —
 partitioned_prefix.partition_date_source = "EventTime" | "DeliveryTime", or
 simple_prefix = true for the legacy non-partitioned layout.
EOT
 type = object({
 target_bucket = string
 target_prefix = optional(string, "log/")
 target_object_key_format = optional(object({
 partitioned_prefix = optional(object({
 partition_date_source = string
 }))
 simple_prefix = optional(bool)
 }))
 })
 default = null
}

###############################################################################
# Lifecycle management (optional)
###############################################################################

variable "lifecycle_rules" {
 description = <<EOT
Map of lifecycle rules keyed by rule id. Empty (default) means no lifecycle
configuration. Each rule transitions or expires objects (and noncurrent versions)
to manage storage cost and retention.

 - status: "Enabled" (default) or "Disabled".
 - filter: optional scoping. The module renders the correct provider shape
 automatically: a single predicate is set directly, multiple
 predicates (or >1 tag) are wrapped in an `and` block, and an absent
 filter applies the rule to all objects.
 - prefix: object key prefix.
 - object_size_greater_than: minimum object size in bytes.
 - object_size_less_than: maximum object size in bytes.
 - tags: map of object tags that must all match.
 - abort_incomplete_multipart_upload_days: days before aborting incomplete MPUs.
 - expiration: { days | date | expired_object_delete_marker }.
 - transitions: list of { days | date, storage_class } (current versions).
 - noncurrent_version_expiration: { noncurrent_days, newer_noncurrent_versions }.
 - noncurrent_version_transitions: list of
 { noncurrent_days, newer_noncurrent_versions, storage_class }.

 lifecycle_rules = {
 expire-tmp = {
 filter = { prefix = "tmp/" }
 expiration = { days = 30 }
 }
 archive-old = {
 transitions = [{ days = 90, storage_class = "GLACIER" }]
 noncurrent_version_expiration = { noncurrent_days = 365 }
 }
 }
EOT
 type = map(object({
 status = optional(string, "Enabled")
 filter = optional(object({
 prefix = optional(string)
 object_size_greater_than = optional(number)
 object_size_less_than = optional(number)
 tags = optional(map(string))
 }))
 abort_incomplete_multipart_upload_days = optional(number)
 expiration = optional(object({
 days = optional(number)
 date = optional(string)
 expired_object_delete_marker = optional(bool)
 }))
 transitions = optional(list(object({
 days = optional(number)
 date = optional(string)
 storage_class = string
 })), [])
 noncurrent_version_expiration = optional(object({
 noncurrent_days = number
 newer_noncurrent_versions = optional(number)
 }))
 noncurrent_version_transitions = optional(list(object({
 noncurrent_days = number
 newer_noncurrent_versions = optional(number)
 storage_class = string
 })), [])
 }))
 default = {}

 validation {
 condition = alltrue([for k, r in var.lifecycle_rules: contains(["Enabled", "Disabled"], r.status)])
 error_message = "Each lifecycle rule status must be \"Enabled\" or \"Disabled\"."
 }
}

variable "transition_default_minimum_object_size" {
 description = <<EOT
Default minimum object size behavior applied to the lifecycle configuration.
Null (default) uses the AWS default ("all_storage_classes_128K" — objects under
128 KB are not transitioned). Set "varies_by_storage_class" to allow smaller
objects to transition. Only relevant when lifecycle_rules is non-empty.
EOT
 type = string
 default = null

 validation {
 condition = var.transition_default_minimum_object_size == null || contains(["all_storage_classes_128K", "varies_by_storage_class"], coalesce(var.transition_default_minimum_object_size, "x"))
 error_message = "transition_default_minimum_object_size must be \"all_storage_classes_128K\", \"varies_by_storage_class\", or null."
 }
}

###############################################################################
# CORS (optional)
###############################################################################

variable "cors_rules" {
 description = <<EOT
List of CORS rules for browser cross-origin access. Empty (default) means no CORS
configuration. Order is preserved.

 - id: optional rule id.
 - allowed_methods: HTTP methods allowed (GET, PUT, POST, DELETE, HEAD).
 - allowed_origins: origins permitted (e.g. ["https://app.example.com"]).
 - allowed_headers: request headers allowed in a preflight (optional).
 - expose_headers: response headers exposed to the browser (optional).
 - max_age_seconds: how long the browser may cache a preflight response (optional).
EOT
 type = list(object({
 id = optional(string)
 allowed_methods = list(string)
 allowed_origins = list(string)
 allowed_headers = optional(list(string))
 expose_headers = optional(list(string))
 max_age_seconds = optional(number)
 }))
 default = []
}

###############################################################################
# Static website (optional)
###############################################################################

variable "website" {
 description = <<EOT
Static website hosting configuration. Null (default) disables it. Enabling website
hosting usually requires relaxing the public_access_block and adding a public-read
policy — treat this as a documented exception and prefer fronting the bucket with
CloudFront + OAC instead of public website hosting.

 - index_document: index suffix (e.g. "index.html").
 - error_document: error key (e.g. "error.html").
 - redirect_all_requests_to: { host_name, protocol } — mutually exclusive with
 index_document (redirects the whole bucket).
 - routing_rules: list of { condition, redirect } routing rules.
EOT
 type = object({
 index_document = optional(string)
 error_document = optional(string)
 redirect_all_requests_to = optional(object({
 host_name = string
 protocol = optional(string)
 }))
 routing_rules = optional(list(object({
 condition = optional(object({
 http_error_code_returned_equals = optional(string)
 key_prefix_equals = optional(string)
 }))
 redirect = object({
 host_name = optional(string)
 http_redirect_code = optional(string)
 protocol = optional(string)
 replace_key_prefix_with = optional(string)
 replace_key_with = optional(string)
 })
 })), [])
 })
 default = null

 validation {
 condition = var.website == null || !(try(var.website.index_document, null) != null && try(var.website.redirect_all_requests_to, null) != null)
 error_message = "website cannot set both index_document and redirect_all_requests_to."
 }
}

###############################################################################
# Event notifications (optional)
###############################################################################

variable "notification" {
 description = <<EOT
Bucket event notification configuration. Null (default) disables it. Targets are
referenced by ARN and created elsewhere; their resource policy must allow
s3.amazonaws.com to publish/invoke. A bucket has at most one notification
configuration, so this module owns the full set.

 - eventbridge: send all events to Amazon EventBridge (default false).
 - lambda_functions: list of { id?, lambda_function_arn, events,
 filter_prefix?, filter_suffix? }.
 - queues: list of { id?, queue_arn, events, filter_prefix?, filter_suffix? }.
 - topics: list of { id?, topic_arn, events, filter_prefix?, filter_suffix? }.
EOT
 type = object({
 eventbridge = optional(bool, false)
 lambda_functions = optional(list(object({
 id = optional(string)
 lambda_function_arn = string
 events = list(string)
 filter_prefix = optional(string)
 filter_suffix = optional(string)
 })), [])
 queues = optional(list(object({
 id = optional(string)
 queue_arn = string
 events = list(string)
 filter_prefix = optional(string)
 filter_suffix = optional(string)
 })), [])
 topics = optional(list(object({
 id = optional(string)
 topic_arn = string
 events = list(string)
 filter_prefix = optional(string)
 filter_suffix = optional(string)
 })), [])
 })
 default = null
}

###############################################################################
# Replication (optional) — requires versioning Enabled
###############################################################################

variable "replication" {
 description = <<EOT
Cross-Region / Same-Region Replication (CRR/SRR) configuration. Null (default)
disables it. Requires versioning_status = "Enabled" on this (source) bucket and on
every destination bucket. The replication IAM role is created elsewhere and passed
by ARN (the Terraform identity needs iam:PassRole on it).

 - role_arn: ARN of the IAM role S3 assumes to replicate (required; from tf_mod_aws_iam_role).
 - token: optional Object Lock token (only for Object-Lock-enabled buckets).
 - rules: map keyed by rule id, each with:
 - status: "Enabled" (default) or "Disabled".
 - priority: rule priority (required when rules overlap).
 - delete_marker_replication: replicate delete markers (default false).
 - filter: { prefix?, tags? } scoping (V2; absent = all objects).
 - source_selection_criteria: { sse_kms_encrypted_objects?, replica_modifications? }.
 - destination:
 - bucket_arn: destination bucket ARN (required).
 - storage_class: replica storage class (optional).
 - replica_kms_key_id: CMK ARN for the replica (SSE-KMS).
 - account: destination owner account (cross-account).
 - access_control_translation_owner: "Destination" to change replica owner.
 - metrics: { status?, event_threshold_minutes? } replication metrics.
 - replication_time: { status?, minutes? } S3 RTC (requires metrics).
EOT
 type = object({
 role_arn = string
 token = optional(string)
 rules = map(object({
 status = optional(string, "Enabled")
 priority = optional(number)
 delete_marker_replication = optional(bool, false)
 filter = optional(object({
 prefix = optional(string)
 tags = optional(map(string))
 }))
 source_selection_criteria = optional(object({
 sse_kms_encrypted_objects = optional(bool)
 replica_modifications = optional(bool)
 }))
 destination = object({
 bucket_arn = string
 storage_class = optional(string)
 replica_kms_key_id = optional(string)
 account = optional(string)
 access_control_translation_owner = optional(string)
 metrics = optional(object({
 status = optional(string, "Enabled")
 event_threshold_minutes = optional(number, 15)
 }))
 replication_time = optional(object({
 status = optional(string, "Enabled")
 minutes = optional(number, 15)
 }))
 })
 }))
 })
 default = null

 validation {
 condition = var.replication == null || var.versioning_status == "Enabled"
 error_message = "replication requires versioning_status = \"Enabled\"."
 }

 validation {
 condition = var.replication == null || can(regex("^arn:aws[a-zA-Z-]*:iam::", var.replication.role_arn))
 error_message = "replication.role_arn must be an IAM role ARN (arn:aws:iam::...)."
 }

 validation {
 condition = var.replication == null || alltrue([for k, r in var.replication.rules: contains(["Enabled", "Disabled"], r.status)])
 error_message = "Each replication rule status must be \"Enabled\" or \"Disabled\"."
 }
}

###############################################################################
# Intelligent-Tiering (optional)
###############################################################################

variable "intelligent_tiering" {
 description = <<EOT
S3 Intelligent-Tiering archive configurations, keyed by configuration name. Empty
(default) means none (objects still use the frequent/infrequent access tiers
automatically when the bucket's storage class is INTELLIGENT_TIERING). Each entry
opts objects into the deeper ARCHIVE_ACCESS / DEEP_ARCHIVE_ACCESS tiers.

 - status: "Enabled" (default) or "Disabled".
 - filter: optional { prefix?, tags? } scoping (prefix and tags may combine).
 - tierings: list of { access_tier, days } — access_tier is "ARCHIVE_ACCESS"
 (>= 90 days) or "DEEP_ARCHIVE_ACCESS" (>= 180 days).

 intelligent_tiering = {
 archive = {
 tierings = [
 { access_tier = "ARCHIVE_ACCESS", days = 90 },
 { access_tier = "DEEP_ARCHIVE_ACCESS", days = 180 },
 ]
 }
 }
EOT
 type = map(object({
 status = optional(string, "Enabled")
 filter = optional(object({
 prefix = optional(string)
 tags = optional(map(string))
 }))
 tierings = list(object({
 access_tier = string
 days = number
 }))
 }))
 default = {}

 validation {
 condition = alltrue([for k, c in var.intelligent_tiering: contains(["Enabled", "Disabled"], c.status)])
 error_message = "Each intelligent_tiering status must be \"Enabled\" or \"Disabled\"."
 }

 validation {
 condition = alltrue([for k, c in var.intelligent_tiering: alltrue([for t in c.tierings: contains(["ARCHIVE_ACCESS", "DEEP_ARCHIVE_ACCESS"], t.access_tier)])])
 error_message = "Each intelligent_tiering tiering access_tier must be ARCHIVE_ACCESS or DEEP_ARCHIVE_ACCESS."
 }
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to the bucket. These merge with provider-level
default_tags; resource tags win on key conflict. The computed tags_all output
reflects the merged set. Note: the v4 split configuration sub-resources
(versioning, encryption, policy, lifecycle, etc.) are not independently
taggable — only the bucket carries tags.
EOT
 type = map(string)
 default = {}
}
