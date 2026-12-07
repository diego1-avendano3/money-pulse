resource "random_id" "state_bucket_suffix" {
  byte_length = 4
}

# checkov:skip=CKV_AWS_18: access logging adds cost/complexity for a single-person lab's own
# Terraform state bucket, with no other principal able to reach it (public access fully
# blocked below) — specs/phase-0.5.md §3.1 cost guardrail, AWS-PLAN.md §1.3.
# checkov:skip=CKV_AWS_145: SSE-S3 (AES256) is the spec's explicit choice over a
# customer-managed KMS key for this bucket (specs/phase-0.5.md task 4). AWS-PLAN.md §1.3
# only allows a customer-managed KMS key as a time-boxed "lab con fecha de borrado"
# (Phase 4), never a standing resource like the Terraform state bucket.
# TODO(checkov): confirm the exact check ID for "S3 bucket should have event notifications
# enabled" (commonly cited as CKV2_AWS_62, not verified against the checkov version that
# will run in CI — specs/phase-0.5.md task 8) and replace this comment with a real
# `checkov:skip=<ID>:...`. Reason ready to use: this is a Terraform state bucket with no
# consumer other than Terraform itself — there is no event notification target.
resource "aws_s3_bucket" "terraform_state" {
  bucket = "moneypulse-tfstate-${random_id.state_bucket_suffix.hex}"

  tags = {
    ttl = "none" # permanent resource of this module — specs/phase-0.5.md §3.1
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "terraform_state_deny_insecure_transport" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  policy = data.aws_iam_policy_document.terraform_state_deny_insecure_transport.json
}
