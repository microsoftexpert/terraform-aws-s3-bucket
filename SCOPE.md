# terraform-aws-s3-bucket — SCOPE

Composite module for a secure-by-default Amazon S3 bucket. It owns the bucket and
the full set of v4 split configuration sub-resources so that a single module call
produces an encrypted, private, versioned, TLS-only bucket aligned with the Casey's
(NPI / GLBA / FCA) baseline.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_s3_bucket.this`

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_s3_bucket` — keystone
- `aws_s3_bucket_versioning`
- `aws_s3_bucket_server_side_encryption_configuration`
- `aws_s3_bucket_public_access_block`
- `aws_s3_bucket_policy`
- `aws_s3_bucket_ownership_controls`
- `aws_s3_bucket_lifecycle_configuration`
- `aws_s3_bucket_logging`
- `aws_s3_bucket_cors_configuration`
- `aws_s3_bucket_notification`
- `aws_s3_bucket_replication_configuration`
- `aws_s3_bucket_website_configuration`
- `aws_s3_bucket_acl`
- `aws_s3_bucket_intelligent_tiering_configuration`

## Out-of-scope resources (consumed by reference)

Referenced by `arn`/`id`, never created here:

- KMS CMK for SSE-KMS — `kms_key_arn` (from `terraform-aws-kms`)
- Log-delivery target bucket — `logging.target_bucket` (another `terraform-aws-s3-bucket`)
- Replication destination bucket + IAM replication role — `arn` inputs
- Notification targets (SNS topic / SQS queue / Lambda function) — by `arn`
- IAM principals named in the bucket policy — by `arn`

## Consumes

| Input | Type | Source module |
|---|---|---|
| `kms_key_arn` | `string` (KMS key ARN) | `terraform-aws-kms` |
| `logging.target_bucket` | `string` (bucket id) | `terraform-aws-s3-bucket` (log archive) |
| `replication.role_arn` | `string` (IAM role ARN) | `terraform-aws-iam-role` |
| `replication.rules[*].destination.bucket_arn` | `string` (bucket ARN) | `terraform-aws-s3-bucket` (DR region) |
| `notification.*.arn` | `string` (SNS/SQS/Lambda ARN) | app integration modules |

## Required IAM permissions

Least-privilege actions the Terraform identity needs (scope to the bucket ARN where possible):

| Action | Required for |
|---|---|
| `s3:CreateBucket`, `s3:DeleteBucket` | Bucket lifecycle |
| `s3:PutBucketVersioning`, `s3:GetBucketVersioning` | Versioning config |
| `s3:PutEncryptionConfiguration`, `s3:GetEncryptionConfiguration` | SSE-KMS / SSE-S3 |
| `s3:PutBucketPublicAccessBlock`, `s3:GetBucketPublicAccessBlock` | Public access block |
| `s3:PutBucketPolicy`, `s3:GetBucketPolicy`, `s3:DeleteBucketPolicy` | TLS-only / access policy |
| `s3:PutBucketOwnershipControls` | Object ownership |
| `s3:PutLifecycleConfiguration` | Lifecycle rules |
| `s3:PutBucketLogging` | Access logging |
| `s3:PutBucketCORS`, `s3:PutBucketNotification` | CORS / event notifications |
| `s3:PutReplicationConfiguration`, `iam:PassRole` | CRR/SRR (passes the replication role) |
| `s3:PutBucketWebsite`, `s3:PutBucketAcl`, `s3:PutIntelligentTieringConfiguration` | Optional features |
| `s3:PutBucketTagging`, `s3:GetBucketTagging` | Tagging |

If a CMK is supplied, the identity also needs `kms:DescribeKey` on `kms_key_arn`, and
the bucket's writers need `kms:GenerateDataKey`/`kms:Decrypt` (granted on the key, not here).

## AWS Prerequisites

- **No service-linked role** required for S3 itself.
- **CMK (optional):** for SSE-KMS, a KMS key must exist (wire `kms_key_arn` from `terraform-aws-kms`). Its key policy must allow the bucket's principals to use the key.
- **Replication (optional):** an IAM role assumable by `s3.amazonaws.com` with replication permissions, and a destination bucket with versioning enabled.
- **Logging (optional):** a target log-archive bucket that grants S3 log delivery.
- **Global namespace:** bucket names are globally unique across all AWS accounts.
- **Quotas:** soft limit of 10,000 buckets per account (raisable); 100 by default before a quota increase.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Bucket name/id | most consumers |
| `arn` | Bucket ARN (`arn:aws:s3:::<name>`) — cross-resource reference type | IAM policies, CloudTrail, Config, replication |
| `bucket` | Bucket name | CLI / policy references |
| `bucket_domain_name` | `<name>.s3.amazonaws.com` | CloudFront origin |
| `bucket_regional_domain_name` | Region-specific domain | CloudFront origin (recommended) |
| `hosted_zone_id` | Route 53 hosted zone id for the bucket region | alias records |
| `region` | The bucket's Region | cross-region wiring / verification |
| `versioning_status` | `Enabled` or `Suspended` | replication preflight / audit |
| `sse_algorithm` | Resolved SSE mode (`AES256` / `aws:kms` / `aws:kms:dsse`) | compliance verification |
| `bucket_policy_json` | Merged managed policy JSON (`null` when none) | audit / review |
| `lifecycle_rule_ids` | Managed lifecycle rule ids | inspection |
| `replication_rule_ids` | Managed replication rule ids (`[]` when none) | inspection |
| `intelligent_tiering_names` | Managed Intelligent-Tiering config names | inspection |
| `tags_all` | All tags incl. provider `default_tags` | governance/audit |

## Provider gotchas

- **`bucket` is FORCE-NEW.** Changing the bucket name destroys and recreates the bucket (and requires it be empty first). Names must be lowercase and DNS-compliant.
- **Split-resource ordering / eventual consistency.** The config sub-resources depend on `aws_s3_bucket.this`; ownership controls should settle before an ACL is applied. Destroy can fail if the bucket is not empty (`force_destroy` defaults to `false` for safety).
- **`tags` vs `tags_all`.** `var.tags` flows to `aws_s3_bucket.this.tags`; `tags_all` is the computed merge of resource tags over provider `default_tags` (resource tags win). `default_tags` is the **caller's** provider-block concern, never set in the module.
- **`arn` is the cross-resource reference type** (`arn:aws:s3:::<name>` — no region/account segment).
- **ACLs are disabled by default** via bucket-owner-enforced ownership; `aws_s3_bucket_acl` is only rendered when ownership is relaxed to a setting that permits ACLs.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Encryption at rest | SSE enabled (SSE-S3; SSE-KMS when `kms_key_arn` set) | `sse_algorithm` / supply CMK |
| Public access | all four `public_access_block` flags `true` | `public_access_block` overrides (documented exception) |
| Versioning | `Enabled` | `versioning_status = "Suspended"` |
| Object ownership | `BucketOwnerEnforced` (ACLs disabled) | `object_ownership` change |
| Transport security | TLS-only bucket policy (`aws:SecureTransport = false` deny) | `enforce_tls = false` (discouraged) |
| Accidental deletion | `force_destroy = false` | `force_destroy = true` |

## Design decisions

- One composite owns the entire v4 split-resource set so callers get a complete,
  consistent bucket from a single call rather than wiring a dozen resources.
- Replication, website, CORS, notification, intelligent tiering, and lifecycle are
  all **optional** (`optional(object(...), null)` / `map(object(...))` defaulting empty)
  and rendered via `dynamic` blocks — absent unless configured.
- Cross-account/region log-archive and replication buckets are referenced by `arn`,
  keeping this module's blast radius to a single bucket.
