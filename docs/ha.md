# Laboratorio de alta disponibilidad (HA)

Objetivo: si un nodo cae o no arranca, sus VMs arrancan solas en el otro nodo
(equivalente a un cluster de conmutacion por error de Hyper-V).

| Hyper-V | Proxmox | Laboratorio |
|---------|---------|-------------|
| Failover Cluster | ha-manager | lab-cluster |
| CSV / SAN / SMB3 | Almacenamiento compartido | NFS en el Mac (mac-nfs) |
| Testigo de quorum | QDevice | VM qdev (192.168.64.9) |
| Aislamiento de nodo | Fencing por watchdog | Incluido en Proxmox |

## Fase 1: NFS en el Mac

- Carpeta `/Users/Shared/pve-nfs` (fuera del home para evitar permisos de privacidad de macOS).
- `/etc/exports`: `/Users/Shared/pve-nfs -alldirs -maproot=root -network 192.168.64.0 -mask 255.255.255.0`
- `sudo nfsd enable; sudo nfsd restart; showmount -e localhost`
- En el cluster (una vez, se replica a todos los nodos):
  `pvesm add nfs mac-nfs --server 192.168.64.1 --export /Users/Shared/pve-nfs --content images --options vers=3`
- Nota: `showmount` justo tras `nfsd restart` puede dar `RPC: Program not registered`; esperar unos segundos.
- Nota: los ficheros los crea root (`maproot=root`); gestionarlos desde los nodos, no desde el Finder.

## Fase 2: testigo QDevice

- VM `qdev` en UTM: Debian 13 arm64, 1 vCPU, 1 GB RAM, 8 GB disco, IP fija 192.168.64.9.
- En qdev: paquete `corosync-qnetd` y claves de root de los nodos (`/etc/pve/priv/authorized_keys`).
- Rutas /32 a traves del Mac en ambos sentidos (qdev <-> pve1/pve2), por el aislamiento de la red de UTM.
- En los nodos: paquete `corosync-qdevice` y `pvecm qdevice setup 192.168.64.9` desde pve1.
- Resultado: `Expected votes: 3`, `Total votes: 3`, `Quorum: 2`, `Flags: Quorate Qdevice`.
