output "resource_group_name" {
  description = "Resource group containing the application infrastructure."
  value       = data.azurerm_resource_group.app.name
}

output "public_ip_address" {
  description = "Public IP assigned to the VM."
  value       = module.compute.public_ip_address
}

output "application_url" {
  description = "URL for the Compose frontend."
  value       = "http://${module.compute.public_ip_address}:8080"
}

output "ssh_command" {
  description = "SSH command for the VM administrator."
  value       = "ssh ${var.admin_username}@${module.compute.public_ip_address}"
}
