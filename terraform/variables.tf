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
