variable "aws_region" {
  description = "AWS region where the Terraform state bucket is created."
  type        = string
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for the remote Terraform state."
  type        = string

  validation {
    condition     = length(var.state_bucket_name) >= 3 && length(var.state_bucket_name) <= 63
    error_message = "state_bucket_name must contain between 3 and 63 characters."
  }
}