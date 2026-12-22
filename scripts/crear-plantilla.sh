#!/usr/bin/env bash
# Crea la plantilla 9000 (Debian 13 arm64 cloud-init) en un nodo Proxmox ARM. Ejecutar como root en pve1.
# Uso: ./crear-plantilla.sh /root/mac.pub [almacenamiento]   (almacenamiento por defecto: local)
# Ver incidencias 10 y 11: UEFI obligatorio, cloud-init en scsi1 y clave SSH desde el principio.
set -euo pipefail
PUBKEY="${1:?Falta la ruta de la clave publica SSH}"; STORE="${2:-local}"; ID=9000
IMG=/var/lib/vz/template/debian-13-genericcloud-arm64.qcow2
[ -f "$IMG" ] || wget -q --show-progress -O "$IMG" \
  https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-arm64.qcow2
qm create $ID --name debian13-cloud --memory 1024 --cores 1 --cpu host \
  --bios ovmf --efidisk0 "$STORE:1,efitype=4m" \
  --scsihw virtio-scsi-pci --scsi0 "$STORE:0,import-from=$IMG" --scsi1 "$STORE:cloudinit" \
  --boot order=scsi0 --net0 virtio,bridge=vmbr0 --serial0 socket --vga serial0 \
  --ciuser jorge --sshkeys "$PUBKEY" --ipconfig0 ip=dhcp
# Comprobar que la clave llego a cloud-init antes de convertirla en plantilla (incidencia 11)
qm cloudinit dump $ID user | grep -A1 ssh_authorized_keys
qm template $ID
echo ">> Plantilla $ID creada en $STORE"
