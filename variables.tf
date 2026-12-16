variable "azure_region" {
  description = "Region de Azure donde se crean los recursos"
  type        = string
  default     = "eastus"
}

variable "tamano_vm" {
  description = "Tamano de la maquina virtual"
  type        = string
  default     = "Standard_B1s"
}
