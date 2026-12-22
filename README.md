# Laboratorio Proxmox VE + Terraform + Ansible en Mac Apple Silicon

Laboratorio local para practicar automatizacion de infraestructura sobre un cluster Proxmox VE
virtualizado en un MacBook Air M5 (16 GB, macOS 27).

## Arquitectura

| Capa | Componente | Detalle |
|------|------------|---------|
| L0 | macOS + UTM | Backend Apple Virtualization (necesario para virtualizacion anidada) |
| L1 | pve1, pve2 | Debian 13 arm64 + Proxmox VE 9.3 (kernel 7.0 pve), 5 GB RAM, 2 vCPU, 40 GB |
| L2 | VMs de prueba | Debian arm64 con KVM, creadas por Terraform |

Red: red compartida (NAT) de UTM `192.168.64.0/24`, gateway y DNS `192.168.64.1`.

| Nodo | IP | Web |
|------|----|-----|
| pve1 | 192.168.64.3 | https://192.168.64.3:8006 |
| pve2 | 192.168.64.5 | https://192.168.64.5:8006 |

## Objetivos

1. Cluster Proxmox de 2 nodos
2. Despliegue de VMs con Terraform (provider `bpg/proxmox`)
3. Migracion de VMs entre nodos (`migrate = true`)
4. Actualizacion progresiva de nodos con Ansible
5. Balanceador HAProxy delante de las VMs

## Contenido

- `scripts/instalar-pve.sh`: instala Proxmox VE sobre Debian 13 arm64 en dos fases
- `docs/incidencias.md`: problemas encontrados durante el montaje y su solucion

## Estado

- [x] pve1 y pve2 instalados (Proxmox VE 9.3 sobre Debian 13 arm64)
- [x] Cluster `lab-cluster` de 2 nodos con quorum
- [x] Terraform: despliegue de VMs (web1 en pve1, web2 en pve2)
- [x] Migracion de VMs entre nodos (en caliente, ~3 s de corte)
- [x] Actualizacion progresiva con Ansible (sin reinicio de VMs)
- [ ] Balanceador HAProxy
