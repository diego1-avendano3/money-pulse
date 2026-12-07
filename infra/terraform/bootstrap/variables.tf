variable "github_repo" {
  description = "GitHub repo allowed to assume the plan-only OIDC role, as \"owner/name\" (specs/phase-0.5.md §4.3)."
  type        = string
  default     = "diego1-avendano3/money-pulse"
}
