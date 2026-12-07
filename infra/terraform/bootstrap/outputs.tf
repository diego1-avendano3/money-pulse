output "state_bucket_name" {
  description = "Name of the Terraform state bucket. No account ID in it — named with a random_id suffix (specs/phase-0.5.md task 4)."
  value       = aws_s3_bucket.terraform_state.bucket
}

output "state_bucket_arn" {
  description = "ARN of the Terraform state bucket. S3 bucket ARNs don't carry an account ID, unlike IAM ARNs."
  value       = aws_s3_bucket.terraform_state.arn
}

output "github_oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider. Unlike the bucket outputs above, this ARN embeds this account's ID — avoid pasting it anywhere public (specs/phase-0.5.md §4.7)."
  value       = aws_iam_openid_connect_provider.github.arn
}

output "github_plan_role_arn" {
  description = "ARN of the moneypulse-github-plan role, for the GitHub Actions workflow's `role-to-assume`. Embeds this account's ID — avoid pasting it anywhere public (specs/phase-0.5.md §4.7)."
  value       = aws_iam_role.github_plan.arn
}
