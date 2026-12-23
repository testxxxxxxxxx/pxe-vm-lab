# PXE Virtual Lab (QEMU/KVM Thin-Client Infrastructure)

A stateless network boot (PXE / UEFI) system. It allows workstations to boot and run **QEMU/KVM** virtual machines directly over the network without using a local hard drive, utilizing RAM-based *Copy-on-Write* overlays and *Bridged Networking*.

---

## System Architecture

```mermaid
sequenceDiagram
    participant Client as Workstation (UEFI Client)
    participant DHCP as Server: dnsmasq (ProxyDHCP + TFTP)
    participant HTTP as Server: Nginx (HTTP)
    participant NFS as Server: NFS (/srv/vms)

    Client->>DHCP: 1. PXE over IPv4 request
    DHCP-->>Client: 2. Serve ipxe.efi bootloader (TFTP)
    Client->>DHCP: 3. Request from inside iPXE (DHCP option 175)
    DHCP-->>Client: 4. Chainload http://SERVER_IP/menu.ipxe
    Client->>HTTP: 5. Fetch menu & boot selected entry (vm=... kernel param)
    HTTP-->>Client: 6. Download vmlinuz, initrd.img & filesystem.squashfs to RAM
    Note over Client: Boot minimal Linux (Xorg + Openbox)<br/>Create br0 bridge + randomized MAC
    Client->>NFS: 7. Mount /srv/vms (Read-Only)
    Note over Client: Create /tmp/overlay.qcow2 in RAM<br/>Launch QEMU/KVM in fullscreen
```

---

## Key Features

* **Zero Local Disk Footprint:** The entire host OS runs exclusively in RAM (*Live Netboot*).
* **Base Image Protection (Copy-on-Write):** Clients mount the NFS share as `ro` (*read-only*) and write all runtime changes to a temporary `qcow2` overlay in `/tmp` (RAM). Rebooting resets the VM to its clean state.
* **Bridged Networking (`br0`):** The startup script dynamically detects the client's active physical NIC, creates a `br0` bridge, and generates a randomized MAC address for the VM to prevent LAN collisions.
* **Kiosk Mode & Auto-Shutdown:** Automatic console login on `tty1`, bare Xorg/Openbox startup without a desktop environment, and automatic host power-off once the virtual machine exits.

---

## Repository Structure

```text
pxe-virt-lab/
├── server/                    # Main Debian server configuration
│   ├── dnsmasq.conf           # ProxyDHCP + TFTP (UEFI & iPXE chainloading)
│   ├── exports                # NFS share configuration (/srv/vms)
│   └── menu.ipxe              # iPXE boot menu script
└── client-image/              # Client netboot image config for Debian live-build
    └── config/
        ├── package-lists/
        │   └── my.list.chroot # Package list (linux-image, live-boot, xorg, openbox, qemu)
        └── includes.chroot/
            ├── etc/
            │   ├── systemd/system/getty@tty1.service.d/autologin.conf
            │   └── xdg/openbox/autostart
            ├── root/.profile
            └── usr/local/bin/start-vm.sh
```

---

## Quick Deployment

### 1. Server Setup (Debian)
1. Install the required services:
   ```bash
   sudo apt update && sudo apt install -y dnsmasq nginx nfs-kernel-server wget
   ```
2. Download the `ipxe.efi` bootloader into the TFTP root:
   ```bash
   sudo mkdir -p /srv/tftp /var/www/html/kvm /srv/vms
   sudo wget -O /srv/tftp/ipxe.efi https://ipxe.org
   ```
3. Copy the configuration files from `server/` to their target paths (`/etc/dnsmasq.conf`, `/etc/exports`, `/var/www/html/menu.ipxe`), updating the server IP address and network interface name.
4. Apply and restart the services:
   ```bash
   sudo exportfs -ra
   sudo systemctl restart dnsmasq nginx nfs-kernel-server
   ```

### 2. Building the Client Image (`live-build`)
1. Inside `client-image/`, initialize the configuration and build the netboot image:
   ```bash
   lb config \
     --distribution bookworm \
     --binary-images netboot \
     --security false \
     --apt-indices false \
     --linux-packages none \
     --bootappend-live "boot=live components quiet splash"

   sudo lb build
   ```
2. Transfer the generated artifacts (`chroot/boot/vmlinuz-*`, `chroot/boot/initrd.img-*`, `binary/live/filesystem.squashfs`) to `/var/www/html/kvm/` on the server as `vmlinuz`, `initrd.img`, and `filesystem.squashfs`.

### 3. Adding New Virtual Machines
1. Place a virtual disk image (e.g., `debian_lab.qcow2`) into `/srv/vms/` on the server.
2. Add a corresponding menu entry in `/var/www/html/menu.ipxe`, passing the filename via the `vm=debian_lab.qcow2` kernel parameter.