resource "proxmox_virtual_environment_vm" "web" {
  for_each = var.vms

  name            = each.key
  node_name       = each.value.node
  vm_id           = each.value.vm_id
  tags            = ["terraform", each.value.role]
  migrate         = true # cambiar node_name migra la VM en lugar de recrearla
  stop_on_destroy = true # la imagen no lleva qemu-guest-agent

  clone {
    vm_id        = var.template_id
    node_name    = var.template_node
    datastore_id = var.datastore
    full         = true
  }

  agent {
    enabled = false
  }

  cpu {
    cores = 1
    type  = "host"
  }

  memory {
    dedicated = 1024
  }

  network_device {
    bridge = "vmbr0"
  }

  initialization {
    interface    = "scsi1" # la maquina ARM 'virt' no tiene IDE
    datastore_id = var.datastore

    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = var.gateway
      }
    }

    dns {
      servers = [var.gateway]
    }

    user_account {
      username = "jorge"
      keys     = [trimspace(file(pathexpand(var.ssh_public_key)))]
    }
  }
}

output "vms" {
  value = { for k, v in var.vms : k => "${v.ip} en ${v.node}" }
}
