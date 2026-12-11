resource "azurerm_resource_group" "app" {
  name     = "${var.name_prefix}-rg"
  location = var.location

  tags = {
    project   = "cc-turnos-cprl"
    milestone = "hito3"
  }
}

module "network" {
  source = "./modules/network"

  name_prefix         = var.name_prefix
  location            = azurerm_resource_group.app.location
  resource_group_name = azurerm_resource_group.app.name
  ssh_source_cidr     = var.ssh_source_cidr
  web_source_cidr     = var.web_source_cidr
}

module "compute" {
  source = "./modules/compute"

  name_prefix         = var.name_prefix
  location            = azurerm_resource_group.app.location
  resource_group_name = azurerm_resource_group.app.name
  subnet_id           = module.network.public_subnet_id
  admin_username      = var.admin_username
  ssh_public_key      = var.ssh_public_key
  vm_size             = var.vm_size
}
