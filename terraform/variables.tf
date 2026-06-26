variable "region" {
  description = "AWS region"
  type        = string
    default     = "sa-east-1"
}

variable "project_name" {
  description = "Project name used for resource naming"
  type        = string
  default     = "lambda-02"
}

variable "github_repo" {
  description = "GitHub repository for OIDC trust policy (e.g., cristiangomezdev/lambda-testing)"
  type        = string
}
