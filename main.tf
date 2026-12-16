# 1. Configuracion de Terraform: bloqueo de versiones
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0" # Acepta 4.x, nunca salta a 5.0
    }
  }
}

# 2. Proveedor de Azure
# La suscripcion se lee de la variable de entorno ARM_SUBSCRIPTION_ID
provider "azurerm" {
  features {}
}

# 3. Grupo de recursos
resource "azurerm_resource_group" "rg" {
  name     = "rg-techustart-tf"
  location = var.azure_region
}

# 4. Red basica
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-techustart"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

resource "azurerm_subnet" "subnet" {
  name                 = "subnet-web"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_public_ip" "ip" {
  name                = "ip-techustart"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

# 5. Grupo de seguridad: solo se abre el puerto 80 (HTTP)
resource "azurerm_network_security_group" "nsg" {
  name                = "nsg-web"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  security_rule {
    name                       = "permitir-http"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

# 6. Interfaz de red: une la VM con la subred y la IP publica
resource "azurerm_network_interface" "nic" {
  name                = "nic-web"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "interna"
    subnet_id                     = azurerm_subnet.subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.ip.id
  }
}

# Aplica el grupo de seguridad a la interfaz de red
resource "azurerm_network_interface_security_group_association" "nic_nsg" {
  network_interface_id      = azurerm_network_interface.nic.id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

# 7. Maquina virtual Linux (Ubuntu Server 24.04 LTS)
resource "azurerm_linux_virtual_machine" "vm" {
  name                  = "vm-techustart-web"
  location              = azurerm_resource_group.rg.location
  resource_group_name   = azurerm_resource_group.rg.name
  size                  = var.tamano_vm
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.nic.id]

  # Acceso solo con llave SSH, sin contrasena
  disable_password_authentication = true

  admin_ssh_key {
    username   = "azureuser"
    public_key = file(pathexpand("~/.ssh/id_rsa.pub"))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # 8. Automatizacion: instala Apache en el primer arranque
  custom_data = base64encode(<<-EOF
    #!/bin/bash
    sudo apt update && sudo apt install apache2 -y
  EOF
  )

  # La regla de seguridad queda aplicada antes de encender la VM
  depends_on = [azurerm_network_interface_security_group_association.nic_nsg]
}

# 9. Salida: IP publica de la VM
output "ip_publica" {
  description = "Abrir en el navegador con http://"
  value       = azurerm_public_ip.ip.ip_address
}
