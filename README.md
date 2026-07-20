# 🟧 AWS **S3 Bucket** Terraform Module

> **A secure-by-default Amazon S3 bucket — encrypted, versioned, fully public-access-blocked, TLS-only, with the entire v4 split-resource set (lifecycle, logging, CORS, notifications, replication, website, intelligent-tiering) from one module call.** Built for the AWS provider **v6.x**.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC)
![aws](https://img.shields.io/badge/aws-6.x-FF9900)
![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![type](https://img.shields.io/badge/type-composite-8957E5)
![resources](https://img.shields.io/badge/resources-14-2E7D32)

---

## 🧩 Overview

- 🪣 Creates an **S3 bucket** (`aws_s3_bucket`) and owns the full set of **v4 split configuration sub-resources**, so one call yields a complete, consistent bucket instead of a dozen hand-wired resources.
- 🔐 **Encryption at rest is always on** — SSE-S3 (AES256) by default, automatically SSE-KMS when a `kms_key_arn` is supplied (with an S3 Bucket Key to cut KMS costs).
- 🛡️ **All four Block Public Access flags are `true`** by default — the bucket cannot be made public via ACL or policy unless you deliberately relax them.
- 🕰️ **Versioning is `Enabled`** by default, so overwritten and deleted objects stay recoverable (and replication and most data-protection features depend on it).
- 🔒 **TLS-only** — a bucket policy denies any request made over plaintext HTTP (`aws:SecureTransport = false`), merged with any caller-supplied statements.
- 👤 **ACLs disabled** via `BucketOwnerEnforced` object ownership — the AWS-recommended posture.
- ♻️ Optional **lifecycle**, **access logging**, **CORS**, **event notifications**, **CRR/SRR replication**, **static website**, and **intelligent-tiering** — all absent unless configured, rendered through `dynamic` blocks.

> 💡 **Why it matters:** a public or unencrypted S3 bucket is one of the largest blast-radius mistakes in a regulated FI handling PII. This module makes the *encrypted, private, versioned, TLS-only* posture the path of least resistance — weakening it requires an explicit, documented opt-out.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

```mermaid
flowchart LR
 iam["terraform-aws-iam-role"]
 kms["terraform-aws-kms"]
 s3["terraform-aws-s3-bucket"]
 logs3["terraform-aws-s3-bucket<br/>(log archive)"]
 drs3["terraform-aws-s3-bucket<br/>(DR replica target)"]
 cf["terraform-aws-cloudfront"]
 ct["terraform-aws-cloudtrail"]
 cfg["terraform-aws-config"]
 eb["terraform-aws-eventbridge"]

 kms -->|kms_key_arn| s3
 iam -->|replication.role_arn| s3
 logs3 -->|logging.target_bucket| s3
 s3 -->|replication destination_bucket_arn| drs3
 s3 -->|bucket_regional_domain_name| cf
 s3 -->|arn / bucket name| ct
 s3 -->|s3_bucket_name| cfg
 s3 -->|notification eventbridge| eb

 style s3 fill:#FF9900,color:#fff
```

S3 is a **widely-consumed storage foundation**: it takes a CMK ARN from `terraform-aws-kms` and (for replication) an IAM role ARN from `terraform-aws-iam-role`, and it feeds CloudFront origins, CloudTrail/Config delivery, EventBridge, and DR replica buckets downstream.

---

## 🧬 What this module builds

```mermaid
flowchart TD
 subgraph module["terraform-aws-s3-bucket"]
 bkt["aws_s3_bucket.this<br/>(keystone)"]
 own["aws_s3_bucket_ownership_controls.this<br/>(BucketOwnerEnforced)"]
 pab["aws_s3_bucket_public_access_block.this<br/>(all 4 flags on)"]
 ver["aws_s3_bucket_versioning.this<br/>(Enabled)"]
 sse["aws_s3_bucket_server_side_encryption_configuration.this<br/>(SSE-S3 / SSE-KMS)"]
 pol["aws_s3_bucket_policy.this<br/>(TLS-only deny, optional)"]
 acl["aws_s3_bucket_acl.this<br/>(optional)"]
 log["aws_s3_bucket_logging.this<br/>(optional)"]
 lc["aws_s3_bucket_lifecycle_configuration.this<br/>(optional)"]
 cors["aws_s3_bucket_cors_configuration.this<br/>(optional)"]
 web["aws_s3_bucket_website_configuration.this<br/>(optional)"]
 ntf["aws_s3_bucket_notification.this<br/>(optional)"]
 rep["aws_s3_bucket_replication_configuration.this<br/>(optional)"]
 it["aws_s3_bucket_intelligent_tiering_configuration.this<br/>(for_each, optional)"]
 end

 bkt --> own
 bkt --> pab
 bkt --> ver
 bkt --> sse
 pab --> pol
 own --> acl
 bkt --> log
 ver --> lc
 bkt --> cors
 bkt --> web
 bkt --> ntf
 ver --> rep
 bkt --> it

 kms["terraform-aws-kms (kms_key_arn)"] -.-> sse
 iamrole["terraform-aws-iam-role (role_arn)"] -.-> rep

 style bkt fill:#FF9900,color:#fff
```

| Resource | Role | Created when |
|---|---|---|
| `aws_s3_bucket.this` | Keystone bucket | Always |
| `aws_s3_bucket_ownership_controls.this` | Object ownership (`BucketOwnerEnforced`) | Always |
| `aws_s3_bucket_public_access_block.this` | Block Public Access (4 flags) | Always |
| `aws_s3_bucket_versioning.this` | Versioning state | Always |
| `aws_s3_bucket_server_side_encryption_configuration.this` | SSE-S3 / SSE-KMS | Always |
| `aws_s3_bucket_policy.this` | TLS-only deny + caller statements | `enforce_tls = true` **or** `policy != null` |
| `aws_s3_bucket_acl.this` | Canned ACL | `acl != null` **and** ownership ≠ `BucketOwnerEnforced` |
| `aws_s3_bucket_logging.this` | Server access logging | `logging != null` |
| `aws_s3_bucket_lifecycle_configuration.this` | Lifecycle rules | `lifecycle_rules` non-empty |
| `aws_s3_bucket_cors_configuration.this` | CORS rules | `cors_rules` non-empty |
| `aws_s3_bucket_website_configuration.this` | Static website | `website != null` |
| `aws_s3_bucket_notification.this` | Event notifications | `notification != null` |
| `aws_s3_bucket_replication_configuration.this` | CRR/SRR | `replication != null` (requires versioning `Enabled`) |
| `aws_s3_bucket_intelligent_tiering_configuration.this` | Archive tiering (`for_each`) | `intelligent_tiering` non-empty |

> ℹ️ The optional resources are gated with `for_each` over a single-element map (e.g. `{ this =... }`) rather than `count`, so their addressing stays stable as configuration is added or removed.

---

## ✅ Provider / Versions

| Requirement | Version |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/aws` | `>= 6.0, < 7.0` |

The module declares only `required_providers` and inherits the caller's configured `aws` provider — there is **no `provider {}` block** and **no `region` variable**; the bucket lives in the provider's Region.

---

## 🔑 Required IAM Permissions

The Terraform identity needs the following actions. Scope to the bucket ARN (`arn:aws:s3:::<name>`) where possible.

| Action | Required for | Notes |
|---|---|---|
| `s3:CreateBucket`, `s3:DeleteBucket` | Bucket lifecycle | `DeleteBucket` only on destroy |
| `s3:PutBucketVersioning`, `s3:GetBucketVersioning` | Versioning config | Secure default `Enabled` |
| `s3:PutEncryptionConfiguration`, `s3:GetEncryptionConfiguration` | SSE-S3 / SSE-KMS | — |
| `s3:PutBucketPublicAccessBlock`, `s3:GetBucketPublicAccessBlock` | Block Public Access | — |
| `s3:PutBucketPolicy`, `s3:GetBucketPolicy`, `s3:DeleteBucketPolicy` | TLS-only / access policy | — |
| `s3:PutBucketOwnershipControls`, `s3:GetBucketOwnershipControls` | Object ownership | — |
| `s3:PutBucketAcl` | Canned ACL | Only when ownership is relaxed |
| `s3:PutLifecycleConfiguration`, `s3:GetLifecycleConfiguration` | Lifecycle rules | — |
| `s3:PutBucketLogging` | Access logging | Target bucket must grant S3 log delivery |
| `s3:PutBucketCORS` | CORS rules | — |
| `s3:PutBucketNotification` | Event notifications | Target resource policies must allow `s3.amazonaws.com` |
| `s3:PutReplicationConfiguration` + `iam:PassRole` | CRR/SRR | **`iam:PassRole`** on `replication.role_arn` is required |
| `s3:PutIntelligentTieringConfiguration` | Intelligent-Tiering | — |
| `s3:PutBucketWebsite` | Static website | — |
| `s3:PutBucketTagging`, `s3:GetBucketTagging` | Tagging | — |
| `kms:DescribeKey` | SSE-KMS read-back | Only when `kms_key_arn` is supplied |

> ℹ️ **`iam:PassRole` is required only for replication** — it passes the S3 replication role (`replication.role_arn`) to the service. No service-linked role is auto-created by S3.
>
> ⚠️ For SSE-KMS, the **CMK's key policy** (not this module) must allow the bucket's *writers* `kms:GenerateDataKey` and *readers* `kms:Decrypt` — those grants live on the key, configured by `terraform-aws-kms`.

---

## 📋 AWS Prerequisites

- **Service:** S3 is enabled in every account and Region by default — no opt-in required. **No service-linked role** is needed for S3 itself.
- **Global namespace:** bucket **names are globally unique across all AWS accounts**. A `BucketAlreadyExists` / `BucketAlreadyOwnedByYou` error means the name is taken. Prefer `bucket_prefix` for generated/ephemeral buckets so plans never collide on a hard-coded global name.
- **CMK (optional, for SSE-KMS):** a KMS key must already exist — wire `kms_key_arn` from `terraform-aws-kms`. Its key policy must allow the bucket's principals to use the key.
- **Logging (optional):** a target log-archive bucket that grants the S3 **log-delivery** principal write access. Wire `logging.target_bucket` from another `terraform-aws-s3-bucket`.
- **Replication (optional):** an IAM role assumable by `s3.amazonaws.com` with replication permissions (wire `replication.role_arn` from `terraform-aws-iam-role`), versioning `Enabled` on **both** source and every destination bucket, and the destination bucket pre-existing.
- **Notification targets (optional):** the SNS topic / SQS queue / Lambda function resource policy must allow `s3.amazonaws.com` to publish/invoke.
- **Region:** the bucket inherits the caller's provider Region — there is **no `region` variable**. (No us-east-1 global constraint applies to S3 buckets themselves.)
- **Quotas:** a soft limit of **100 buckets** per account by default, raisable to **1,000** (general-purpose buckets) via Service Quotas.

---

## 📁 Module Structure

```text
terraform-aws-s3-bucket/
├── providers.tf # required_providers (aws >= 6.0, < 7.0); no provider block
├── variables.tf # bucket identity, encryption, public access, policy, lifecycle, logging,
│ # cors, website, notification, replication, intelligent_tiering, tags
├── main.tf # aws_s3_bucket.this + the full v4 split-resource set
├── outputs.tf # id, arn, bucket, domain names, hosted_zone_id, config state, tags_all
├── README.md # this file
└── SCOPE.md # in/out-of-scope, IAM, prerequisites, gotchas, design decisions
```

---

## ⚙️ Quick Start

Smallest working call — an encrypted, versioned, fully private, TLS-only bucket:

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-app-data"

  tags = {
    Environment = "prod"
    DataClass   = "PII"
  }
}

# Wire the bucket into downstream consumers:
# origin_domain = module.bucket.bucket_regional_domain_name # CloudFront
# resource_arn = module.bucket.arn # IAM policy
```

> ⚠️ Always pin the source with `?ref=v1.0.0` — never a branch.

---

## 🔌 Cross-Module Contract

### Consumes

| Input | Type | Source module |
|---|---|---|
| `kms_key_arn` | `string` (KMS key ARN) | `terraform-aws-kms` |
| `logging.target_bucket` | `string` (bucket id) | `terraform-aws-s3-bucket` (log archive) |
| `replication.role_arn` | `string` (IAM role ARN) | `terraform-aws-iam-role` |
| `replication.rules[*].destination.bucket_arn` | `string` (bucket ARN) | `terraform-aws-s3-bucket` (DR Region) |
| `notification.{lambda_functions,queues,topics}[*].*_arn` | `string` (Lambda/SQS/SNS ARN) | app-integration modules |

### Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Bucket id (the bucket name) | Most consumers |
| `arn` | Bucket ARN (`arn:aws:s3:::<name>`) — the canonical cross-resource reference | IAM policies, CloudTrail, Config, replication, KMS key policies |
| `bucket` | Bucket name | CLI / policy resource references |
| `bucket_domain_name` | `<name>.s3.amazonaws.com` | CloudFront origin (non-regional) |
| `bucket_regional_domain_name` | `<name>.s3.<region>.amazonaws.com` | CloudFront origin (recommended) |
| `hosted_zone_id` | Route 53 hosted zone id for the bucket's Region | Route 53 alias records |
| `region` | The bucket's Region | Cross-Region wiring / verification |
| `versioning_status` | `Enabled` or `Suspended` | Replication preflight / audit |
| `sse_algorithm` | Resolved SSE mode (`AES256` / `aws:kms` / `aws:kms:dsse`) | Compliance verification |
| `bucket_policy_json` | Merged managed policy JSON (`null` when none) | Audit / review |
| `lifecycle_rule_ids` / `replication_rule_ids` / `intelligent_tiering_names` | Managed rule/config keys | Inspection |
| `tags_all` | All tags incl. provider `default_tags` | Governance / audit |

---

## 📚 Example Library

<details>
<summary><strong>1 · Minimal — encrypted, versioned, private, TLS-only</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-app-data"
}
```
</details>

<details>
<summary><strong>2 · Generated name with <code>bucket_prefix</code> (avoids global-name collisions)</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  # The provider appends a unique suffix; bucket and bucket_prefix are mutually exclusive.
  bucket_prefix = "casey-ephemeral-"
}
```
</details>

<details>
<summary><strong>3 · With tags (merges with provider <code>default_tags</code>)</strong></summary>

```hcl
# Provider-level default_tags are the CALLER's concern, set once:
provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = {
      ManagedBy = "Terraform"
      Owner     = "platform-team"
    }
  }
}

module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-app-data"

  # Resource tags MERGE with default_tags; resource tags win on key conflict.
  tags = {
    Environment = "prod"
    DataClass   = "PII" # overrides any default_tags DataClass
  }
}

# module.bucket.tags_all == { ManagedBy, Owner, Environment, DataClass }
```
</details>

<details>
<summary><strong>4 · Customer-managed KMS (SSE-KMS) wired from terraform-aws-kms</strong></summary>

```hcl
module "bucket_kms" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-kms?ref=v1.0.0"
  name   = "bucket-sse"

  providers = {
    aws         = aws
    aws.replica = aws
  }
}

module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-secure-data"

  # sse_algorithm auto-resolves to "aws:kms"; bucket_key_enabled defaults to true.
  kms_key_arn = module.bucket_kms.arn
}
```
</details>

<details>
<summary><strong>5 · Dual-layer SSE-KMS (DSSE) for the most sensitive data</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket        = "casey-classified"
  kms_key_arn   = module.bucket_kms.arn
  sse_algorithm = "aws:kms:dsse" # dual-layer server-side encryption
}
```
</details>

<details>
<summary><strong>6 · Access logging to a log-archive bucket (cross-module)</strong></summary>

```hcl
module "log_archive" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"
  bucket = "casey-log-archive"
  # The log-archive bucket grants the S3 log-delivery principal write access.
}

module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-app-data"

  logging = {
    target_bucket = module.log_archive.id
    target_prefix = "app-data/"
    target_object_key_format = {
      partitioned_prefix = { partition_date_source = "EventTime" }
    }
  }
}
```
</details>

<details>
<summary><strong>7 · Lifecycle — transition then expire, plus noncurrent-version cleanup</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-archive"

  lifecycle_rules = {
    expire-tmp = {
      filter     = { prefix = "tmp/" }
      expiration = { days = 30 }
    }
    archive-old = {
      transitions = [
        { days = 90, storage_class = "GLACIER" },
        { days = 365, storage_class = "DEEP_ARCHIVE" },
      ]
      noncurrent_version_expiration          = { noncurrent_days = 365, newer_noncurrent_versions = 3 }
      abort_incomplete_multipart_upload_days = 7
    }
    # Multiple predicates are auto-wrapped in an `and` block by the module:
    big-logs = {
      filter     = { prefix = "logs/", object_size_greater_than = 1048576, tags = { archive = "true" } }
      expiration = { days = 180 }
    }
  }
}
```
</details>

<details>
<summary><strong>8 · CORS for browser uploads</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-uploads"

  cors_rules = [
    {
      allowed_methods = ["GET", "PUT", "POST"]
      allowed_origins = ["https://app.example.com"]
      allowed_headers = ["*"]
      expose_headers  = ["ETag"]
      max_age_seconds = 3000
    }
  ]
}
```
</details>

<details>
<summary><strong>9 · Event notifications — EventBridge + SQS + Lambda</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-ingest"

  notification = {
    eventbridge = true # send all events to EventBridge
    queues = [
      {
        queue_arn     = module.ingest_queue.arn
        events        = ["s3:ObjectCreated:*"]
        filter_prefix = "incoming/"
      }
    ]
    lambda_functions = [
      {
        lambda_function_arn = module.scanner.arn
        events              = ["s3:ObjectCreated:Put"]
        filter_suffix       = ".csv"
      }
    ]
  }
}
# Target resource policies must allow s3.amazonaws.com to publish/invoke.
```
</details>

<details>
<summary><strong>10 · Intelligent-Tiering archive configuration</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-cold-data"

  intelligent_tiering = {
    archive = {
      filter = { prefix = "cold/" }
      tierings = [
        { access_tier = "ARCHIVE_ACCESS", days = 90 },
        { access_tier = "DEEP_ARCHIVE_ACCESS", days = 180 },
      ]
    }
  }
}
```
</details>

<details>
<summary><strong>11 · Cross-Region replication (CRR) wired from IAM + KMS</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket            = "casey-primary"
  versioning_status = "Enabled" # required for replication (the default)

  replication = {
    role_arn = module.replication_role.arn # from terraform-aws-iam-role; needs iam:PassRole
    rules = {
      to-dr = {
        priority                  = 1
        delete_marker_replication = true
        filter                    = { prefix = "data/" }
        destination = {
          bucket_arn         = module.dr_bucket.arn # versioning Enabled on the destination
          storage_class      = "STANDARD_IA"
          replica_kms_key_id = module.dr_kms.arn
          metrics            = { status = "Enabled", event_threshold_minutes = 15 }
          replication_time   = { status = "Enabled", minutes = 15 } # S3 RTC
        }
      }
    }
  }
}
```
</details>

<details>
<summary><strong>12 · Object Lock (WORM) for SEC 17a-4 / legal hold</strong></summary>

```hcl
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket              = "casey-immutable-records"
  object_lock_enabled = true # FORCE-NEW; forces versioning on permanently
  # The Object Lock retention rule itself is configured outside this module
  # (aws_s3_bucket_object_lock_configuration).
}
```
</details>

<details>
<summary><strong>13 · Static website hosting (public exception) — fronted by CloudFront preferred</strong></summary>

```hcl
# ⚠️ Public website hosting requires relaxing Block Public Access — a documented
# exception. Prefer a private bucket + CloudFront + OAC instead of this pattern.
module "site" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket = "casey-public-site"

  # OPT-OUT: allow public access for genuine static-site serving.
  public_access_block = {
    block_public_acls       = false
    block_public_policy     = false
    ignore_public_acls      = false
    restrict_public_buckets = false
  }

  # OPT-OUT: ACLs needed by some site tooling.
  object_ownership = "BucketOwnerPreferred"
  acl              = "public-read"

  website = {
    index_document = "index.html"
    error_document = "error.html"
  }

  # Caller statement merged with the TLS-only deny:
  policy = jsonencode({
    Statement = [{
      Sid       = "PublicRead"
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "arn:aws:s3:::casey-public-site/*"
    }]
  })
}
```
</details>

<details>
<summary><strong>14 · Secure-by-default opt-out (scratch bucket) — EXCEPTION</strong></summary>

```hcl
# ⚠️ Weakens the baseline. Document the exception and get sign-off.
module "scratch" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket_prefix     = "casey-scratch-"
  force_destroy     = true        # OPT-OUT: destroy deletes a non-empty bucket
  versioning_status = "Suspended" # OPT-OUT: no version history
  enforce_tls       = false       # OPT-OUT: TLS-only deny removed (discouraged)
}
```
</details>

<details>
<summary><strong>15 · End-to-end composition — IAM → KMS → S3 → CloudFront (mandatory finale)</strong></summary>

```hcl
# 1) Replication role (for CRR) and a CMK for SSE-KMS
module "replication_role" {
  source             = "git::https://github.com/microsoftexpert/terraform-aws-iam-role?ref=v1.0.0"
  name               = "s3-replication"
  assume_role_policy = data.aws_iam_policy_document.s3_replication_trust.json
}

module "bucket_kms" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-kms?ref=v1.0.0"
  name   = "app-data-sse"

  providers = {
    aws         = aws
    aws.replica = aws
  }
}

# 2) The secure bucket — SSE-KMS, logging, lifecycle
module "bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"

  bucket      = "casey-app-data"
  kms_key_arn = module.bucket_kms.arn # ARN is the cross-resource reference

  lifecycle_rules = {
    archive = { transitions = [{ days = 90, storage_class = "GLACIER" }] }
  }

  tags = { Environment = "prod", DataClass = "PII" }
}

# 3) CloudFront uses the bucket's regional domain as an origin
module "cdn" {
  source        = "git::https://github.com/microsoftexpert/terraform-aws-cloudfront?ref=v1.0.0"
  origin_domain = module.bucket.bucket_regional_domain_name
}
```
</details>

---

## 📥 Inputs

> ℹ️ High-level grouping below.

- **Identity (FORCE-NEW):** `bucket` *or* `bucket_prefix` (mutually exclusive; leave both null to let the provider name it).
- **Bucket-level (FORCE-NEW where noted):** `force_destroy` (default `false`), `object_lock_enabled` (default `false`, FORCE-NEW).
- **Versioning:** `versioning_status` (default `"Enabled"`), `versioning_mfa_delete`.
- **Encryption:** `kms_key_arn` (null ⇒ SSE-S3), `sse_algorithm` (auto-resolves), `bucket_key_enabled` (default `true`).
- **Public access & ownership:** `public_access_block` (all four flags default `true`), `object_ownership` (default `"BucketOwnerEnforced"`), `acl`.
- **Transport & policy:** `enforce_tls` (default `true`), `policy` (JSON, merged with the TLS deny).
- **Optional features:** `logging`, `lifecycle_rules` + `transition_default_minimum_object_size`, `cors_rules`, `website`, `notification`, `replication`, `intelligent_tiering`.
- **Universal:** `tags`.

---

## 🧾 Outputs

- `id` — the bucket id (its name).
- `arn` — the bucket ARN (the canonical cross-resource reference).
- `bucket` — the bucket name.
- `bucket_domain_name`, `bucket_regional_domain_name` — CloudFront origin domains (prefer the regional form).
- `hosted_zone_id` — Route 53 hosted zone id for the bucket's Region.
- `region` — the bucket's Region.
- `versioning_status`, `sse_algorithm` — resolved configuration state for verification.
- `bucket_policy_json` — `try(..., null)`: the merged managed policy JSON, **null** when no policy is managed.
- `lifecycle_rule_ids`, `replication_rule_ids`, `intelligent_tiering_names` — managed rule/config keys (empty when unused).
- `tags_all` — merged resource + provider `default_tags`.

> ℹ️ No outputs are `sensitive` — this module emits no secrets.

---

## 🧠 Architecture Notes

- **ARN / id formats.**
 - Bucket ARN: `arn:aws:s3:::<name>` — **no region or account segment** (S3 bucket names are globally unique, so the ARN needs neither). This is what IAM policies, CloudTrail, Config, and replication reference.
 - Object ARN: `arn:aws:s3:::<name>/*` (used in the TLS-only deny statement and access policies).
 - `id` equals the bucket name.
- **Force-new / immutable fields.** `bucket`, `bucket_prefix`, and `object_lock_enabled` are **FORCE-NEW** — changing any destroys and recreates the bucket (which must be **empty** first). Names must be lowercase, DNS-compliant (3–63 chars). Versioning, once enabled, can be **suspended but never fully removed**.
- **`tags` ↔ `tags_all` ↔ `default_tags`.** `var.tags` flows to `aws_s3_bucket.this.tags`. `tags_all` is the computed merge of resource tags over the provider's `default_tags`; **resource tags win** on key conflict. `default_tags` is the caller's provider-block concern, never set inside the module. **Only the bucket is taggable** — the v4 split sub-resources (versioning, encryption, policy, lifecycle, etc.) carry no tags.
- **Encryption resolution.** `sse_algorithm` resolves automatically: an explicit value wins; otherwise `aws:kms` when `kms_key_arn` is set, else `AES256` (SSE-S3). Encryption is **never off** — there is no plaintext option. The S3 Bucket Key (`bucket_key_enabled`, default `true`) reduces KMS request costs for SSE-KMS and is a no-op for SSE-S3.
- **Eventual consistency / split-resource ordering.** The config sub-resources depend on `aws_s3_bucket.this`. The module orders **ownership controls → ACL** (an ACL is rejected until ownership settles) and **public-access-block → bucket policy** (a policy S3 deems "public" is rejected while `block_public_policy` is on). Lifecycle and replication depend on versioning. A just-created bucket may not be immediately visible to a follow-up API call — re-apply resolves transient `NoSuchBucket`.
- **Destroy ordering.** `force_destroy` defaults to `false`, so a destroy **fails loudly** if the bucket is non-empty rather than silently deleting data. Empty the bucket (including all versions and delete markers) or set `force_destroy = true` for scratch buckets. Terraform tears the split sub-resources down ahead of the bucket.
- **Filter shape (lifecycle & replication).** A single filter predicate is set directly; **two or more predicates (or more than one tag) are auto-wrapped in an `and` block** — the module computes this from the predicate count so you never hand-author the provider's `and` shape.
- **us-east-1.** No global-resource constraint applies to S3 buckets themselves. (A CloudFront distribution *consuming* this bucket as an origin has its own us-east-1 ACM/WAF requirements — see `terraform-aws-cloudfront`.)

---

## 🧱 Design Principles

Secure-by-default posture — each hardened default and the exact variable that relaxes it:

| Posture | Hardened default | Opt-out (variable) |
|---|---|---|
| Encryption at rest | SSE on — SSE-S3, or SSE-KMS when `kms_key_arn` is set | `sse_algorithm` / supply a CMK (encryption can never be turned **off**) |
| Public access | all four `public_access_block` flags `true` | `public_access_block = {... }` overrides (documented exception) |
| Versioning | `versioning_status = "Enabled"` | `versioning_status = "Suspended"` |
| Object ownership | `BucketOwnerEnforced` (ACLs disabled) | `object_ownership` relaxed + `acl` set |
| Transport security | TLS-only bucket policy (`aws:SecureTransport = false` deny) | `enforce_tls = false` (discouraged) |
| Accidental deletion | `force_destroy = false` | `force_destroy = true` |

Additional principles:
- **One composite, one bucket.** The bucket and its entire v4 split-resource set come from a single call — no hand-wiring a dozen resources.
- **Optional features are absent unless configured.** Logging, lifecycle, CORS, website, notifications, replication, and intelligent-tiering materialize only when their variable is supplied; each renders through `dynamic` blocks.
- **External resources by reference.** The CMK, log-archive bucket, replication role/destination, and notification targets are referenced by ARN/id and created elsewhere — keeping this module's blast radius to a single bucket.

---

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check

# plan/apply require valid AWS credentials (profile / SSO / OIDC) and a region:
terraform plan
terraform apply
terraform output
```

> ⚠️ Pin the module source with `?ref=v1.0.0` — never a branch.
> ℹ️ Bucket names are **globally unique** — a `plan` that succeeds can still fail at `apply` with `BucketAlreadyExists` if another account took the name. Prefer `bucket_prefix` for generated buckets.

---

## 🧪 Testing

- `terraform init -backend=false && terraform validate` — offline schema validation.
- `terraform fmt -check` — formatting gate.
- `terraform plan` against a sandbox account — confirm the baseline renders: public-access-block (4 flags `true`), versioning `Enabled`, an SSE rule, ownership `BucketOwnerEnforced`, and the TLS-only deny statement in `bucket_policy_json`.
- After apply, verify `sse_algorithm` and `versioning_status` outputs match intent, and that `aws s3api get-public-access-block` shows all four flags `true`.
- For replication: confirm `replication_rule_ids` is populated and the destination bucket has versioning `Enabled`.

---

## 💬 Example Output

```text
Apply complete! Resources: 6 added, 0 changed, 0 destroyed.

Outputs:

arn = "arn:aws:s3:::casey-app-data"
bucket = "casey-app-data"
bucket_regional_domain_name = "casey-app-data.s3.us-east-1.amazonaws.com"
id = "casey-app-data"
region = "us-east-1"
sse_algorithm = "aws:kms"
versioning_status = "Enabled"
tags_all = {
 "DataClass" = "PII"
 "Environment" = "prod"
 "ManagedBy" = "Terraform"
}
```

---

## 🔍 Troubleshooting

- **Tag drift from `default_tags` overlap.** A key set in both `var.tags` and provider `default_tags` shows the resource value in `tags_all` (resource wins). If a plan keeps re-adding a tag, it is defined in both places with different values — remove the duplicate.
- **Credential-chain failures.** `NoCredentialProviders` / `ExpiredToken` on plan/apply means no valid AWS credentials — set `AWS_PROFILE`, refresh SSO, or confirm the OIDC role assumption succeeded in CI.
- **`BucketAlreadyExists` / `BucketAlreadyOwnedByYou`.** The bucket name is taken in the **global** namespace (another account, or already owned by you). Choose a different `bucket`, or use `bucket_prefix` to generate a unique name.
- **`AccessDenied` applying a bucket policy.** `block_public_policy` rejects any statement S3 deems "public" — a `Principal: "*"` Allow will be blocked while the flag is on. For genuine public access, relax `public_access_block` (a documented exception); otherwise scope the statement to specific principals.
- **ACL ignored / `AccessControlListNotSupported`.** ACLs are disabled under `BucketOwnerEnforced` — the `acl` resource is not even rendered. Set `object_ownership = "BucketOwnerPreferred"` (or `ObjectWriter`) for `acl` to take effect.
- **Replication validation error.** `replication requires versioning_status = "Enabled"` (variable validation) — and **every destination** bucket must also have versioning enabled. `iam:PassRole` denials mean the Terraform identity cannot pass `replication.role_arn`.
- **SSE-KMS `AccessDenied` on object writes.** The **CMK key policy** (not this module) must grant the bucket's writers `kms:GenerateDataKey` and readers `kms:Decrypt` — configure those on the key in `terraform-aws-kms`.
- **Destroy fails — `BucketNotEmpty`.** `force_destroy` defaults to `false`. Empty the bucket (all object versions and delete markers) or set `force_destroy = true` for scratch buckets only.
- **IAM permission denials.** An `s3:Put*` denial means the Terraform identity lacks the action — see [Required IAM Permissions](#-required-iam-permissions).

---

## 🔗 Related Docs

- Terraform Registry — `aws_s3_bucket`, `aws_s3_bucket_versioning`, `aws_s3_bucket_server_side_encryption_configuration`, `aws_s3_bucket_public_access_block`, `aws_s3_bucket_policy`, `aws_s3_bucket_ownership_controls`, `aws_s3_bucket_lifecycle_configuration`, `aws_s3_bucket_logging`, `aws_s3_bucket_cors_configuration`, `aws_s3_bucket_notification`, `aws_s3_bucket_replication_configuration`, `aws_s3_bucket_website_configuration`, `aws_s3_bucket_acl`, `aws_s3_bucket_intelligent_tiering_configuration`
- AWS S3 User Guide — Block Public Access, default encryption (SSE-S3 / SSE-KMS / DSSE), versioning, bucket policies and `aws:SecureTransport`, Object Ownership, replication (CRR/SRR) and RTC, lifecycle management, Object Lock
- AWS Service Quotas — Amazon S3 bucket and request quotas
- module suite — `terraform-aws-kms`, `terraform-aws-iam-role`, `terraform-aws-cloudfront`, `terraform-aws-cloudtrail`, `terraform-aws-config`

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
