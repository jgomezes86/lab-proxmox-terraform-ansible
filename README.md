# Laboratorio Proxmox VE + Terraform + Ansible en Mac Apple Silicon

Cluster Proxmox VE de 2 nodos virtualizado en un MacBook Air M5 (16 GB), gestionado como codigo:
Terraform despliega y migra las VMs, y Ansible actualiza los nodos sin cortar el servicio y configura
un balanceador HAProxy. Incluye la documentacion de cada problema encontrado y su solucion.

## Arquitectura

| Capa | Componente | Detalle |
|------|------------|---------|
| L0 | macOS + UTM | Backend Apple Virtualization (virtualizacion anidada) |
| L1 | pve1, pve2 | Debian 13 arm64 + Proxmox VE 9.3, cluster lab-cluster |
| L2 | lb1, web1, web2 | Debian 13 arm64 cloud-init, creadas por Terraform |

| Maquina | Nodo | IP | Funcion |
|---------|------|----|---------|
| pve1 | - | 192.168.64.3 | Nodo Proxmox |
| pve2 | - | 192.168.64.5 | Nodo Proxmox |
| qdev | - | 192.168.64.9 | Testigo de quorum (QDevice, laboratorio 2) |
| lb1 | pve2 | 192.168.64.200 | HAProxy (:80, estadisticas :8404) |
| web1 | pve1 | 192.168.64.201 | nginx |
| web2 | pve2 | 192.168.64.202 | nginx |

Reparto final tras el laboratorio 2. Discos de las VMs en el NFS del Mac (`mac-nfs`).

Red: NAT compartida de UTM 192.168.64.0/24, gateway y DNS 192.168.64.1 (el Mac). La red de UTM aisla
las VMs entre si en capa 2, asi que el trafico entre nodos y entre VMs se enruta por el Mac con rutas /32.

## Resultados

- [x] Cluster Proxmox de 2 nodos con quorum
- [x] Despliegue de VMs con Terraform (provider bpg/proxmox, plantilla ARM cloud-init)
- [x] Migracion en caliente con Terraform (migrate = true): unos 3 s de corte, sin reinicio de la VM
- [x] Actualizacion progresiva con Ansible: un nodo cada vez, evacuando VMs, sin reiniciar las VMs
- [x] Balanceador HAProxy con failover sin errores (option redispatch)

## Estructura

    scripts/instalar-pve.sh            Instala Proxmox VE sobre Debian 13 arm64 (dos fases)
    scripts/crear-plantilla.sh         Crea la plantilla ARM cloud-init 9000
    terraform/vms.tf                   VMs lb1, web1 y web2 (clonadas de la plantilla)
    terraform/ha.tf                    Recursos de HA de las VMs
    terraform/variables.tf             Nodos, IPs, roles y almacenamiento (datastore)
    ansible/repos-no-subscription.yml  Desactiva los repos enterprise
    ansible/rolling-update.yml         Actualizacion progresiva de los nodos
    ansible/site-vms.yml               Rutas entre VMs, nginx y HAProxy
    docs/incidencias.md                Problemas encontrados, causas y soluciones (laboratorio 1)
    docs/ha.md                         Laboratorio 2: NFS, QDevice, HA, prueba de caida y failback
    docs/rolling-update-*.log          Ejecuciones reales del playbook

## Como reproducirlo

1. Dos VMs en UTM con Apple Virtualization (5 GB, 2 vCPU, 40 GB) con Debian 13 arm64.
2. En cada nodo, como root: instalar-pve.sh <nombre> <ip>, reiniciar y repetir (fase 2).
3. Rutas /32 entre nodos (incidencia 8) y cluster con pvecm create / pvecm add.
4. Token de API terraform@pve!tf (incidencia 16) y plantilla: scripts/crear-plantilla.sh (incidencias 10 y 11).
5. terraform/: copiar terraform.tfvars.example a terraform.tfvars con el token y terraform apply.
   Sin NFS (solo laboratorio 1), usar `-var datastore=local` y quitar `ha.tf`.
6. ansible/: ansible-playbook site-vms.yml; para actualizar nodos, ansible-playbook rolling-update.yml.

El token (terraform.tfvars) y el estado de Terraform no se suben al repositorio.

## Laboratorio 2: alta disponibilidad

Equivalente a un cluster de conmutacion por error de Hyper-V: si un nodo cae, sus VMs arrancan solas en el otro.

- [x] Almacenamiento compartido: NFS servido desde el Mac (`mac-nfs`)
- [x] Testigo de quorum: QDevice en la VM `qdev` (192.168.64.9), 3 votos
- [x] HA declarada en Terraform (`terraform/ha.tf`)
- [x] Caida forzada de pve1: web1 recuperada en pve2 en unos 3,5 min, 0 errores en el servicio
- [x] Failback controlado con Terraform (migracion en caliente)

Para reproducirlo: NFS en el Mac, VM qdev y `pvecm qdevice setup` (fases 1 y 2 de `docs/ha.md`);
despues `terraform apply` con `datastore = "mac-nfs"` (valor por defecto) y `ansible-playbook site-vms.yml`.

Detalle completo, incluida la cronologia de la caida y como apagar y arrancar el entorno, en `docs/ha.md`.

## Estado

Entorno desmontado el 22/12/2026 tras subir todo a este repositorio (ver final de `docs/ha.md`).
