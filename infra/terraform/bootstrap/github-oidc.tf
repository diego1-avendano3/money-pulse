# GitHub's own OIDC-in-AWS docs delegate provider creation to AWS and don't publish a
# thumbprint (https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws,
# "For the provider URL: use https://token.actions.githubusercontent.com"). AWS stopped
# validating against the configured thumbprint in Jul-2023 and checks the full TLS chain
# instead (https://github.blog/changelog/2023-07-13-GitHub-actions-oidc-integration-with-aws-no-longer-requires-pinning-of-intermediate-tls-certificates/).
# Confirmed (2026-12-07): `terraform validate` and `apply` both succeeded against the real
# account with AWS provider 6.75.0 and the thumbprint below — it's still a required
# argument on this provider version, and GitHub's well-known root CA thumbprint works.
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]

  tags = {
    ttl = "none" # permanent resource of this module — specs/phase-0.5.md §3.1
  }
}

data "aws_iam_policy_document" "github_plan_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    # Both conditions together — specs/phase-0.5.md §4.3: without the correct `aud`, the
    # token isn't valid for STS even if `sub` matches.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repo}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_plan" {
  name               = "moneypulse-github-plan"
  assume_role_policy = data.aws_iam_policy_document.github_plan_trust.json

  tags = {
    ttl = "none" # permanent resource of this module — specs/phase-0.5.md §3.1
  }
}

# TODO(checkov): confirm whether checkov flags attaching an AWS managed policy by ARN here,
# and under which check ID, once it runs in CI (specs/phase-0.5.md task 8). Reason ready to
# use if it does: this role only ever runs `terraform plan` (read-only) from GitHub Actions
# on push to main — it never runs `apply` (specs/phase-0.5.md §3.2, §4.3), so ReadOnlyAccess
# is the deliberate ceiling, not an oversight.
resource "aws_iam_role_policy_attachment" "github_plan_read_only" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "github_plan_tflock" {
  statement {
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.terraform_state.arn}/*.tflock"]
  }
}

resource "aws_iam_role_policy" "github_plan_tflock" {
  name   = "tflock-native-locking"
  role   = aws_iam_role.github_plan.id
  policy = data.aws_iam_policy_document.github_plan_tflock.json
}
