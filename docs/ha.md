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

Comandos usados (en qdev, como root):

    apt install -y corosync-qnetd
    # /etc/network/interfaces de qdev:
    auto enp0s1
    iface enp0s1 inet static
            address 192.168.64.9/24
            gateway 192.168.64.1
            post-up ip route replace 192.168.64.3/32 via 192.168.64.1
            post-up ip route replace 192.168.64.5/32 via 192.168.64.1

En cada nodo (ruta hacia qdev dentro del bloque vmbr0 y paquete del cliente):

    post-up ip route replace 192.168.64.9/32 via 192.168.64.1
    apt install -y corosync-qdevice

Desde pve1: `pvecm qdevice setup 192.168.64.9`

## Fase 3: discos de las VMs en el NFS

- Para HA, todo lo de cada VM debe estar en almacenamiento compartido: `scsi0` (sistema), `efidisk0` (UEFI)
  y `scsi1` (cloud-init). Si algo queda en `local`, el otro nodo no puede arrancar la VM.
- Terraform: variable `datastore = "mac-nfs"` usada en `clone.datastore_id` e `initialization.datastore_id`.
- Las VMs no guardan datos, asi que se recrearon (`3 to destroy, 3 to add`) en lugar de mover discos a mano.
  Despues, `ansible-playbook site-vms.yml` las dejo configuradas de nuevo (nginx, HAProxy y rutas).
- Antes de Ansible hay que borrar las claves de host antiguas: `ssh-keygen -R 192.168.64.20X`.
- Reparto final: lb1 en pve2, web1 en pve1, web2 en pve2.
- Comprobacion: `qm config <id> | grep -E '^(scsi0|scsi1|efidisk0):'` -> todo `mac-nfs:`.

## Fase 4: HA como codigo

- `terraform/ha.tf`: un recurso `proxmox_virtual_environment_haresource` por VM, `state = "started"`,
  `max_restart = 1`, `max_relocate = 1`.
- `ha-manager status`: `quorum OK`, master activo, `fencing armed (CRM watchdog active)` y watchdog activo
  en el `lrm` de cada nodo. Un nodo sin VMs protegidas queda en `idle` con el watchdog en espera.

## Fase 5: prueba de caida de pve1 (apagado forzado desde UTM)

Monitores usados en el Mac:

    # Servicio y estado de web1
    while true; do r=$(curl -s -m1 http://192.168.64.200 | awk '{print $3}'); p=$(ping -c1 -t1 192.168.64.201 >/dev/null 2>&1 && echo OK || echo CAIDA); echo "$(date +%H:%M:%S) http=${r:-ERROR} web1=$p"; sleep 2; done
    # Estado de HA visto desde pve2
    while true; do echo "== $(date +%T)"; ssh root@192.168.64.5 'ha-manager status | grep -E "quorum|master|lrm|vm:201"'; sleep 10; done

| Hora | Evento |
|------|--------|
| 15:10:59 | Ultimo contacto de pve1 (apagado forzado) |
| 15:12 | `master pve1` y `lrm pve1` en `old timestamp - dead?`; `quorum OK` gracias al QDevice |
| 15:11-15:14 | El servicio sigue respondiendo con web2 (HAProxy en pve2) |
| ~15:14:30 | pve2 asume el master, aisla a pve1 (fence) y arranca web1 |
| 15:14:34 | web1 responde de nuevo, ya en pve2 (unos 3 min 35 s) |
| 15:14:38 | HAProxy reincorpora web1 al reparto |

- Servicio HTTP: **0 errores** durante toda la caida (dos capas: HAProxy y HA de Proxmox).
- Tardo algo mas de lo tipico (2-3 min) porque pve1 tambien era el master de HA: pve2 espera a que
  caduque su bloqueo antes de asumir el papel.
- Sin QDevice, pve2 se habria quedado con 1 de 2 votos, sin quorum, y no habria arrancado nada.
- A diferencia de una migracion planificada, ante una caida la VM se reinicia en el otro nodo (igual que en Hyper-V).

## Failback

- Al volver pve1 (`lrm pve1 (idle)`), las VMs no vuelven solas: no hay failback automatico.
- Terraform detecta el drift (`node_name: "pve2" -> "pve1"`, `1 to change`) y, con `migrate = true`,
  devuelve web1 a pve1 en caliente. El uptime de web1 se mantuvo (5 min): sin reinicio.
- Despues del `apply`: `terraform plan` -> `No changes`.
- Leccion: Terraform es la fuente de verdad de la ubicacion de las VMs; el failback se hace con un `apply`.

## Operacion: apagar y arrancar el entorno con HA

- Apagar: los dos nodos a la vez (si se apaga uno antes, HA puede llevarse sus VMs al otro) y despues qdev:

      for h in 3 5; do ssh root@192.168.64.$h 'poweroff' & done; wait

- Arrancar: primero qdev, despues pve1 y pve2. HA enciende las VMs sola; comprobar con `ha-manager status`.
- El NFS del Mac arranca con macOS (`nfsd enable`).

## Desmontaje del entorno (22/12/2026)

Tras subir todo a GitHub se elimino el entorno para liberar espacio (unos 23 GB):

1. Comprobar que no habia nada pendiente: `git status -sb` sin `ahead` y sin cambios.
2. Borrar las VMs de UTM: `utmctl delete pve1|pve2|qdev`.
3. Quitar el NFS: `sudo nfsd disable`, borrar la linea de `/etc/exports` y `/Users/Shared/pve-nfs`.
4. Borrar la carpeta local (ISO, estado de Terraform y token) y las claves de host: `ssh-keygen -R 192.168.64.X`.
5. Se conservan UTM, Terraform, Ansible y la clave SSH para futuros laboratorios.
