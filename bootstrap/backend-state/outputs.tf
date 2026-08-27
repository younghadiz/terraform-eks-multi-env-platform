output "bucket_name" {
  description = "S3 Terraform state bucket."
  value       = aws_s3_bucket.terraform_state.bucket
}

output "bucket_region" {
  description = "S3 state bucket region."
  value       = var.region
}