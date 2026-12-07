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

  # specs/phase-0.5.md §4.1, task 6: migrate from the local backend (used for the first
  # apply, task 4) to the S3 bucket this same module created, with native S3 locking
  # (use_lockfile — no DynamoDB lock table). Backend blocks can't reference resources or
  # variables, so the bucket name is a literal here on purpose — it carries no account ID
  # (random_id-suffixed, state-bucket.tf). Migration itself (`terraform init
  # -migrate-state`) is run by the human, not from here.
  backend "s3" {
    bucket       = "moneypulse-tfstate-2075fe5e"
    key          = "bootstrap/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}
