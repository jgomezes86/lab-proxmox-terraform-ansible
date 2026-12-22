# Alta disponibilidad: el cluster mantiene estas VMs encendidas en algun nodo
resource "proxmox_virtual_environment_haresource" "vm" {
  for_each = var.vms

  resource_id  = "vm:${proxmox_virtual_environment_vm.web[each.key].vm_id}"
  state        = "started"
  max_restart  = 1 # reintentos de arranque en el mismo nodo
  max_relocate = 1 # intentos de reubicacion en otro nodo
  comment      = "Gestionada por Terraform"
}
