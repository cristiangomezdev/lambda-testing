output "lambda_arn" {
  description = "ARN of the Lambda function"
  value       = aws_lambda_function.hello.arn
}

output "lambda_name" {
  description = "Name of the Lambda function"
  value       = aws_lambda_function.hello.function_name
}

output "github_actions_role_arn" {
  description = "ARN of the IAM role for GitHub Actions (add as AWS_ROLE_ARN secret)"
  value       = aws_iam_role.github_actions.arn
}

output "tfstate_bucket" {
  description = "S3 bucket name for Terraform remote state"
  value       = aws_s3_bucket.tfstate.bucket
}

output "tfstate_lock_table" {
  description = "DynamoDB table name for Terraform state locking"
  value       = aws_dynamodb_table.tfstate_lock.name
}
