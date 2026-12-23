#!/bin/bash

set -ueo pipefail

VM_NAME=$(grep -oE 'vm=[^ ]+' /proc/cmdline | cut -d'=' -f2)

if [ -z "$VM_NAME" ]; then
    xterm
    exit 0
fi

PHY_IFACE=$(ip route | grep '^default' | awk '{print $5}' | head -n1)

if [ -n "$PHY_IFACE"]; then
	ip link add name br0 type bridge
	ip link set dev br0 up
	ip link set dev "$PHY_IFACE" master br0

	ip addr flush dev "$PHY_IFACE"
	dhclient br0

	mkdir -p /etc/qemu
	echo "allow br0" > /etc/qemu/bridge.conf
	chmod 640 /etc/qemu/bridge.conf
fi

MAC_ADDR=$(printf '52:54:00:%02X:%02X:%02X\n' $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256)))

mkdir -p /mnt/vms
mount -t nfs 192.168.1.83:/srv/vms /mnt/vms
qemu-img create -f qcow2 -b /mnt/vms/${VM_NAME} -F qcow2 /tmp/overlay.qcow2
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -drive file=/tmp/overlay.qcow2,format=qcow2 -netdev bridge,id=ned0,br=br0 -device virtio-net-pci,netdev=net0,mac=${MAC_ADDR} -full-screen
poweroff
