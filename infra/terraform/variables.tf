variable "aws_region" {
  description = "AWS region used for the demo infrastructure."
  type        = string
}

variable "project_name" {
  description = "Project tag prefix."
  type        = string
  default     = "cc-turnos-cprl"
}

variable "environment" {
  description = "Environment tag for this stack."
  type        = string
  default     = "dev"
}

variable "allowed_web_cidr" {
  description = "CIDR allowed to reach the demo web port. Use your public IP /32; 0.0.0.0/0 exposes the demo publicly."
  type        = string

  validation {
    condition     = can(cidrhost(var.allowed_web_cidr, 0)) && var.allowed_web_cidr != "0.0.0.0/0"
    error_message = "allowed_web_cidr must be a valid IPv4 range and cannot expose the application to the entire Internet."
  }
}

variable "instance_type" {
  description = "EC2 instance type; check current regional pricing and quota before applying."
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size_gib" {
  description = "Encrypted EC2 root volume size in GiB."
  type        = number
  default     = 16

  validation {
    condition     = var.root_volume_size_gib >= 8 && var.root_volume_size_gib <= 64
    error_message = "root_volume_size_gib must be between 8 and 64 GiB for this demo."
  }
}