# Incidencias y lecciones aprendidas

## 1. UTM: backend QEMU frente a Apple Virtualization

- **Sintoma:** el asistente de UTM propone QEMU por defecto y marca Apple Virtualization como experimental.
- **Causa:** con QEMU no se expone la virtualizacion anidada; Proxmox no tendria `/dev/kvm` y emularia las VMs.
- **Solucion:** marcar *Usar la Virtualizacion de Apple* (requiere chip M3 o superior y macOS 15+).
- **Comprobacion:** dentro de la VM, `ls -l /dev/kvm` debe existir.
- **Nota:** en esta version de UTM el orden del asistente es Sistema operativo -> Hardware -> Linux (casilla e ISO) -> Almacenamiento.

## 2. Instalador de Debian: eleccion de disco

- **Sintoma:** el particionado ofrece dos discos.
- **Causa:** `sda` (737 MB, Apple Virtual Disk) es el propio ISO; `vda` (42,9 GB, Virtio) es el disco real.
- **Solucion:** instalar siempre en `vda`.

## 3. Consola de la VM sin copiar y pegar

- **Sintoma:** no se pueden pegar comandos en la ventana de UTM.
- **Solucion:** trabajar por SSH desde la terminal del Mac (`ssh jorge@IP` y `su -`). Root no puede entrar por SSH con contrasena por defecto.
- **Leccion:** usar dos pestanas de terminal (Mac y nodo) para no ejecutar comandos en el sitio equivocado.

## 4. Aviso grub-efi-amd64 al quitar el kernel de Debian

- **Sintoma:** `System booted in EFI-mode but 'grub-efi-amd64' meta-package not installed!`
- **Causa:** mensaje del script de Proxmox pensado para x86.
- **Solucion:** ninguna; en arm64 el paquete correcto es `grub-efi-arm64`, ya instalado. Es solo cosmetico.

## 5. IP duplicada en enp0s1 y vmbr0 tras ifreload -a

- **Sintoma:** tras crear `vmbr0`, `enp0s1` conservaba la IP obtenida por DHCP.
- **Causa:** la concesion DHCP anterior seguia activa en la interfaz fisica.
- **Solucion:** reiniciar el nodo.

## 6. Arranque colgado en networking.service (incidencia principal)

- **Sintoma:** tras reiniciar, la VM no llegaba al login ni respondia por SSH. Arrancando sin `quiet` se veia
  `Job networking.service/start running (... / no limit)` y AppArmor denegando a `dhclient`.
- **Causa:** al instalar `proxmox-ve` se genero `/etc/network/interfaces.new` con la configuracion DHCP original.
  Proxmox aplica ese fichero en el siguiente arranque, por lo que piso la configuracion de `vmbr0`.
  El servicio de red quedo esperando indefinidamente a un `dhclient` bloqueado por AppArmor.
- **Recuperacion:**
  1. En GRUB pulsar `e` y anadir al final de la linea `linux`: `systemd.mask=networking.service`
     (GRUB usa teclado ingles: `=` esta en la tecla `¡` del teclado espanol). Arrancar con Ctrl+X.
  2. Entrar como root por la consola.
  3. `rm -f /etc/network/interfaces.new; mkdir -p /etc/network/interfaces.d`
  4. Editar `/etc/network/interfaces` con `nano`: `enp0s1` en `manual` y `vmbr0` estatico con `bridge-ports enp0s1`.
  5. `reboot` (el cambio en GRUB es temporal).
- **Prevencion:** `scripts/instalar-pve.sh` borra `interfaces.new` despues de instalar `proxmox-ve` y antes de escribir la red.
- **Leccion:** en Proxmox, revisar siempre `ls /etc/network/` antes de reiniciar tras cambios de red.

## Configuracion final de red (pve1)

    auto lo
    iface lo inet loopback

    iface enp0s1 inet manual

    auto vmbr0
    iface vmbr0 inet static
            address 192.168.64.3/24
            gateway 192.168.64.1
            bridge-ports enp0s1
            bridge-stp off
            bridge-fd 0

## 7. Script borrado de /tmp tras reiniciar

- **Sintoma:** en la fase 2, `bash /tmp/instalar-pve.sh` -> "No existe el fichero".
- **Causa:** `/tmp` se vacia en cada arranque.
- **Solucion:** copiar el script al home del usuario (`scp ... jorge@IP:~/`). El marcador de fase esta en `/root`, asi que no se pierde.

## 8. Los nodos no se ven entre si (aislamiento en la red compartida de UTM)

- **Sintoma:** `pvecm add 192.168.64.3` -> `500 Can't connect to 192.168.64.3:8006 (No route to host)`.
  Cada nodo llega al gateway `192.168.64.1` y el Mac llega a los dos, pero el ARP entre nodos sale `FAILED`.
- **Causa:** la red compartida (NAT) de Apple Virtualization en UTM aisla las VMs entre si en capa 2;
  cada VM solo ve al Mac.
- **Solucion:** enrutar el trafico entre nodos a traves del Mac con rutas /32 (el ping pasa a `ttl=63`):
  - pve1: `post-up ip route replace 192.168.64.5/32 via 192.168.64.1`
  - pve2: `post-up ip route replace 192.168.64.3/32 via 192.168.64.1`
  Las rutas se anaden dentro del bloque `vmbr0` de `/etc/network/interfaces` para que sobrevivan al reinicio.
- **Nota:** hacen falta las dos rutas a la vez; con solo una, el ping falla porque la respuesta no sabe volver.
- **Impacto:** corosync (knet, unicast UDP) funciona enrutado. Para la red de las VMs de prueba entre nodos
  habra que usar una red superpuesta (SDN VXLAN) en lugar de un puente plano.

## 9. Comandos ejecutados en la terminal equivocada

- **Sintoma:** errores como `git: orden no encontrada` o `pvecm: command not found`.
- **Leccion:** mirar el prompt antes de pegar: `jorge@MacBook...` (Mac), `root@pve1`, `root@pve2`.

## 10. Configuracion necesaria para VMs ARM en Proxmox

- Imagen: `debian-13-genericcloud-arm64.qcow2` importada con `import-from`.
- Firmware UEFI obligatorio: `--bios ovmf --efidisk0 local:1,efitype=4m`.
- La maquina ARM `virt` no tiene IDE: el disco de cloud-init va en `scsi1` (en Terraform: `initialization { interface = "scsi1" }`).
- Consola: `--serial0 socket --vga serial0`.
- La imagen no trae `qemu-guest-agent`: en Terraform `agent { enabled = false }` y `stop_on_destroy = true`.
- Las VMs usan `vmbr0` directamente: la red de UTM les da DHCP, DNS e Internet.

## 11. Clave SSH no aplicada en una VM ya arrancada

- **Sintoma:** `Permission denied (publickey)` tras `qm set --sshkeys` en una VM que ya habia arrancado.
- **Causa:** la clave no llego a la configuracion de cloud-init (`qm cloudinit dump <id> user` no la mostraba).
  Ademas, las imagenes cloud de Debian no permiten SSH con contrasena.
- **Solucion:** crear la plantilla sin arrancarla nunca y con `--ciuser` y `--sshkeys` desde el principio.
  Comprobar siempre con `qm cloudinit dump <id> user` antes de convertirla en plantilla.

## 12. grep sobre la salida de Terraform

- **Sintoma:** `terraform plan | grep '^Plan:'` no encontraba nada y el `apply` encadenado con `&&` no se ejecutaba.
- **Causa:** Terraform colorea la salida con codigos ANSI.
- **Solucion:** usar `-no-color` al filtrar la salida.

## 13. VM recien creada en pve2 sin respuesta (No route to host)

- **Sintoma:** justo tras el `apply`, `web1` respondia por SSH y `web2` no.
- **Causa:** la plantilla esta en almacenamiento local de pve1; el provider clona en pve1, migra a pve2 y arranca,
  lo que tarda mas. No era un fallo de red.
- **Diagnostico:** `tcpdump -eni vmbr0 "ether host <MAC>"` en pve2 mostro trafico NTP y ARP de la VM.
- **Leccion:** esperar uno o dos minutos antes de dar por fallida una VM recien migrada.

## Prueba: migracion en caliente de web1 (pve1 -> pve2) con Terraform

- Cambio: `web1 = { node = "pve2", ... }` en `variables.tf`, con `migrate = true` en el recurso.
- Plan: `0 to add, 1 to change, 0 to destroy` (`node_name: "pve1" -> "pve2"`).
- Resultado: `apply` en 16,5 s; corte de unos 3 s (3 pings perdidos); uptime de la VM intacto (sin reinicio).
- Sin `migrate = true`, el cambio de nodo destruiria y recrearia la VM.

## 14. Repositorio enterprise activo tras instalar proxmox-ve

- **Sintoma:** el playbook fallo en `apt update`: `401 Unauthorized` en `enterprise.proxmox.com`.
- **Causa:** `proxmox-ve` anade `pve-enterprise.sources`, que exige suscripcion.
- **Solucion:** `ansible/repos-no-subscription.yml` marca `Enabled: false` en los repos enterprise.
  Se importa al principio de `rolling-update.yml`.
- **Nota:** `any_errors_fatal: true` detuvo el playbook en pve1 sin cambios y sin tocar pve2.

## Prueba: actualizacion progresiva con Ansible (rolling-update.yml)

- Un nodo cada vez (`serial: 1`): comprobar quorum, evacuar VMs al otro nodo en caliente, `apt full-upgrade`,
  reiniciar, esperar quorum y devolver las VMs.
- Resultado: 2 min 34 s en total, `failed=0` en ambos nodos.
  - pve1: kernel 7.0.14-31 -> 7.0.14-36, sin VMs que mover.
  - pve2: actualizado y reiniciado; web1 y web2 migradas a pve1 y devueltas.
- web1 y web2 mantuvieron 25 min de uptime: no se reiniciaron.
- Al devolver las VMs a su nodo, Terraform no detecta drift (`terraform plan` sin cambios).
- Log completo en `docs/rolling-update-*.log`.

## 15. Las VMs de distintos nodos no se ven entre si

- **Sintoma:** desde lb1 (pve1) no habia ping a web1 (pve2).
- **Causa:** el mismo aislamiento de capa 2 de la red de UTM que afectaba a los nodos (incidencia 8).
- **Solucion:** `ansible/site-vms.yml` crea en cada VM el servicio systemd `lab-routes` con rutas /32
  hacia las demas VMs via `192.168.64.1` (el Mac). Funciona sea cual sea el nodo de cada VM, tambien tras migrar.

## Prueba: balanceo y failover con HAProxy

- Round robin perfecto entre web1 y web2 desde el Mac (`curl http://192.168.64.200`).
- Caida de nginx en web1 (sin `option redispatch`): 1 peticion con error justo en la caida;
  HAProxy saco a web1 en unos 4 s (`check inter 2s fall 2`) y lo reincorporo 4 s despues de volver (`rise 2`).
- Con `retries 2` y `option redispatch`: **0 errores**; la peticion se reintenta en otro servidor.
- Panel de estadisticas: http://192.168.64.200:8404

## 16. Secreto del token de API pegado en un sitio no seguro

- **Sintoma:** el `value` del token `terraform@pve!tf` (secreto de un usuario Administrator) quedo pegado en un chat.
- **Solucion:** regenerarlo y mostrar solo el secreto nuevo, sin compartirlo:
  `pveum user token remove terraform@pve tf && pveum user token add terraform@pve tf --privsep 0`.
- El secreto se guarda solo en `terraform/terraform.tfvars` (excluido en `.gitignore`, permisos 600) y en el gestor
  de contrasenas. En el repositorio solo va `terraform.tfvars.example`.
- **Leccion:** aunque sea un laboratorio, los secretos se tratan como en produccion.
