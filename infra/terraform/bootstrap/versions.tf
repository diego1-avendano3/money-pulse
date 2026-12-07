terraform {
  # specs/phase-0.5.md §3.3: S3 native locking (use_lockfile) needs Terraform >= 1.11.
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }

  # Local backend for this first apply (specs/phase-0.5.md §4.1, task 4). No block needed —
  # local is Terraform's default. Migrating to the S3 backend created by this same module
  # (with use_lockfile = true) is a separate, later task (phase-0.5.md task 6).
}
