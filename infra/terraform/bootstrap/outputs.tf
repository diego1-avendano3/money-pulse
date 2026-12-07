output "state_bucket_name" {
  description = "Name of the Terraform state bucket. No account ID in it — named with a random_id suffix (specs/phase-0.5.md task 4)."
  value       = aws_s3_bucket.terraform_state.bucket
}

output "state_bucket_arn" {
  description = "ARN of the Terraform state bucket. S3 bucket ARNs don't carry an account ID, unlike IAM ARNs."
  value       = aws_s3_bucket.terraform_state.arn
}
