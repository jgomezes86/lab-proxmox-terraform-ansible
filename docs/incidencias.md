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
