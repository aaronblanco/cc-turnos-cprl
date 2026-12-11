variable "subscription_id" {
  description = "Azure subscription ID. This is an identifier, not a credential."
  type        = string
}

variable "location" {
  description = "Azure region in the EU."
  type        = string
  default     = "spaincentral"
}

variable "name_prefix" {
  description = "Prefix for resources created by this stack."
  type        = string
  default     = "ccturnos-h3"
}

variable "admin_username" {
  description = "Linux VM administrator name."
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "Contents of the SSH public key authorized on the VM."
  type        = string
}

variable "ssh_source_cidr" {
  description = "Your public IP in CIDR notation (for example 203.0.113.10/32); SSH is never open to the internet."
  type        = string
}

variable "web_source_cidr" {
  description = "Source CIDR or Azure service tag allowed to reach the demo web port."
  type        = string
  default     = "Internet"
}

variable "vm_size" {
  description = "Azure VM SKU; confirm quota and current cost in your subscription before applying."
  type        = string
  default     = "Standard_B2s_v2"
}
