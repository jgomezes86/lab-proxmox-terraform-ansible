# Prueba de conexion: lista los nodos del cluster
data "proxmox_virtual_environment_nodes" "cluster" {}

output "nodos" {
  value = data.proxmox_virtual_environment_nodes.cluster.names
}
