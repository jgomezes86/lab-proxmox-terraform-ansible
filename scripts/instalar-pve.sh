#!/usr/bin/env bash
# Instala Proxmox VE sobre Debian 13 arm64 (VM de UTM con Apple Virtualization).
# Uso (como root): ./instalar-pve.sh <hostname> <ip>   ej: ./instalar-pve.sh pve2 192.168.64.4
# Se ejecuta dos veces: fase 1 (repos + kernel) -> reboot -> fase 2 (Proxmox + red).
set -euo pipefail
NAME="${1:?Falta hostname}"; IP="${2:?Falta IP}"; GW="192.168.64.1"
STAGE=/root/.pve-install-stage
export DEBIAN_FRONTEND=noninteractive

if [ ! -f "$STAGE" ]; then
  echo ">> Fase 1: hostname, /etc/hosts, repositorio y kernel de Proxmox"
  hostnamectl set-hostname "$NAME"
  sed -i '/127.0.1.1/d' /etc/hosts
  grep -q " $NAME\$" /etc/hosts || echo "$IP $NAME.lab.local $NAME" >> /etc/hosts
  wget -q https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg \
    -O /usr/share/keyrings/proxmox-archive-keyring.gpg
  cat > /etc/apt/sources.list.d/pve-install-repo.sources <<'EOF'
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF
  apt update && apt full-upgrade -y
  apt install -y proxmox-default-kernel
  touch "$STAGE"
  echo ">> Fase 1 OK. Ejecuta 'reboot' y vuelve a lanzar el script con los mismos argumentos."
  exit 0
fi

echo ">> Fase 2: Proxmox VE, limpieza de kernel y red con vmbr0"
IFACE="$(ip -o route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}')"
echo "postfix postfix/main_mailer_type select Local only" | debconf-set-selections
echo "postfix postfix/mailname string $NAME.lab.local" | debconf-set-selections
apt install -y proxmox-ve postfix open-iscsi chrony
apt remove -y linux-image-arm64 'linux-image-6.12*' os-prober || true
update-grub
# Proxmox deja un interfaces.new que se aplica al arrancar y pisaria la config: se borra.
rm -f /etc/network/interfaces.new
mkdir -p /etc/network/interfaces.d
cat > /etc/network/interfaces <<EOF
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

iface $IFACE inet manual

auto vmbr0
iface vmbr0 inet static
        address $IP/24
        gateway $GW
        bridge-ports $IFACE
        bridge-stp off
        bridge-fd 0
EOF
echo "nameserver $GW" > /etc/resolv.conf
pvesm set local --content iso,vztmpl,backup,images,rootdir,snippets
rm -f "$STAGE"
echo ">> Fase 2 OK. Ejecuta 'reboot'. Web: https://$IP:8006"
