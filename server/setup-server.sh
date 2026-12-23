#!/bin/bash

set -ueo pipefail

if [ "$EUID" -ne 0 ]; then
    echo "Error: Please run this script as root (e.g., sudo ./setup-server.sh)"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Installing required packages (dnsmasq, nginx, nfs-kernel-server, wget)..."
apt update
apt install dnsmasq nginx nfs-kernel-server wget -y

echo "Creating directory structure..."
mkdir -p /srv/tftp /var/www/html/kvm /srv/vms
chmod -R 755 /srv/tftp /var/www/html/kvm /srv/vms

echo "Downloading official iPXE UEFI bootloader..."
wget -q --show-progress -O /srv/tftp/ipxe.efi https://boot.ipxe.org/x86_64-efi/ipxe.efi

echo "Deploying configuration files..."

if [ -f /etc/dnsmasq.conf ]; then 
    cp /etc/dnsmasq.conf "/etc/dnsmasq.conf.bak.$(date +%F_%H-%M-%S)"
fi

cp "${SCRIPT_DIR}/dnsmasq.conf" /etc/dnsmasq.conf
cp "${SCRIPT_DIR}/menu.ipxe" /var/www/html/menu.ipxe

if ! grep -q "^/srv/vms" /etc/exports 2>/dev/null; then 
    cat "${SCRIPT_DIR}/exports" >> /etc/exports
else
    echo "Notice: /srv/vms entry already exists in /etc/exports, skipping."
fi

echo "Applying NFS exports and restarting services..."
exportfs -ra
systemctl enable --now dnsmasq nginx nfs-kernel-server
systemctl restart dnsmasq nginx nfs-kernel-server

echo "Done! PXE Virtual Lab server is configured and running."
echo "Next steps:"
echo "  1. Copy vmlinuz, initrd.img, and filesystem.squashfs to /var/www/html/kvm/"
echo "  2. Place your .qcow2 VM images in /srv/vms/"