output "state_bucket_name" {
  description = "Name of the protected S3 bucket used by the main Terraform backend."
  value       = aws_s3_bucket.state.id
}

output "backend_region" {
  description = "Region to use in backend.hcl."
  value       = var.aws_region
}