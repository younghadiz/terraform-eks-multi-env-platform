variable "region" {
  description = "Region for the Terraform state bucket."
  type        = string
  default     = "ca-central-1"
}

variable "bucket_name" {
  description = "Globally unique S3 bucket name."
  type        = string
}