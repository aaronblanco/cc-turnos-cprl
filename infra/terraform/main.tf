locals {
  availability_zone = data.aws_availability_zones.available.names[0]
}

module "network" {
  source = "./modules/network"

  project_name      = var.project_name
  environment       = var.environment
  availability_zone = local.availability_zone
  allowed_web_cidr  = var.allowed_web_cidr
}

module "compute" {
  source = "./modules/compute"

  project_name      = var.project_name
  environment       = var.environment
  instance_type     = var.instance_type
  ami_id            = data.aws_ssm_parameter.amazon_linux_2023.value
  subnet_id         = module.network.public_subnet_id
  security_group_id = module.network.instance_security_group_id
  root_volume_size  = var.root_volume_size_gib
}