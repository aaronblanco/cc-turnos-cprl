output "instance_id" {
  description = "EC2 instance identifier."
  value       = module.compute.instance_id
}

output "instance_public_ip" {
  description = "Public IP address of the demo host."
  value       = module.compute.public_ip
}

output "instance_public_dns" {
  description = "Public DNS name of the demo host."
  value       = module.compute.public_dns
}

output "application_url" {
  description = "HTTP URL for the demo application."
  value       = "http://${module.compute.public_dns}:8080"
}

output "ssm_session_command" {
  description = "AWS CLI command to open a shell without exposing SSH."
  value       = "aws ssm start-session --target ${module.compute.instance_id} --region ${var.aws_region}"
}

output "security_group_id" {
  description = "Security group identifier for drift demonstration."
  value       = module.network.instance_security_group_id
}