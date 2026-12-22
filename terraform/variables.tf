variable "pve_endpoint" {
  description = "URL de la API de Proxmox"
  type        = string
  default     = "https://192.168.64.3:8006/"
}

variable "pve_api_token" {
  description = "Token de API: usuario@realm!id=secreto"
  type        = string
  sensitive   = true
}

variable "template_id" {
  description = "ID de la plantilla cloud-init"
  type        = number
  default     = 9000
}

variable "template_node" {
  description = "Nodo donde esta la plantilla"
  type        = string
  default     = "pve1"
}

variable "gateway" {
  description = "Gateway y DNS de la red de UTM"
  type        = string
  default     = "192.168.64.1"
}

variable "ssh_public_key" {
  description = "Ruta a la clave publica SSH"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "vms" {
  description = "VMs a desplegar: nodo, ID, IP fija y rol"
  type = map(object({
    node  = string
    vm_id = number
    ip    = string
    role  = optional(string, "web")
  }))
  default = {
    lb1  = { node = "pve2", vm_id = 200, ip = "192.168.64.200", role = "lb" }
    web1 = { node = "pve1", vm_id = 201, ip = "192.168.64.201" }
    web2 = { node = "pve2", vm_id = 202, ip = "192.168.64.202" }
  }
}

variable "datastore" {
  description = "Almacenamiento de las VMs (compartido para HA)"
  type        = string
  default     = "mac-nfs"
}
