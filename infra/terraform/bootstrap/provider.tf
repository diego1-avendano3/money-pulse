provider "aws" {
  # Home region of this AWS account, enforced by AWS itself at the account level — not by a
  # Terraform-managed deny policy. See specs/phase-0.5.md §3.1, §4.2, §4.7.
  region = "us-east-2"

  default_tags {
    tags = {
      project = "moneypulse"
      owner   = "diego"
      env     = "always-on"
    }
  }
}
