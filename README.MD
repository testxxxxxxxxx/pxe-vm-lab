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
    Client->>HTTP: 5. Fetch dynamic menu & boot selected entry (vm=... kernel param)
    HTTP-->>Client: 6. Download vmlinuz, initrd.img & filesystem.squashfs to RAM
    Note over Client: Boot minimal Linux (Xorg + Openbox)<br/>Create br0 bridge + randomized MAC
    Client->>NFS: 7. Mount /srv/vms (Read-Only)
    Note over Client: Create /tmp/overlay.qcow2 in RAM<br/>Launch QEMU/KVM in fullscreen
```

---

## Key Features

* **Zero Local Disk Footprint:** The entire host OS runs exclusively in RAM (*Live Netboot*).
* **Base Image Protection (Copy-on-Write):** Clients mount the NFS share as `ro` (*read-only*) and write all runtime changes to a temporary `qcow2` overlay in `/tmp` (RAM). Rebooting resets the VM to its clean state.
* **Dynamic iPXE Menu Generation:** Automatically scans `/srv/vms` for `.qcow2` disk images and rebuilds `menu.ipxe` whenever files are added or removed (via `generate-menu.sh` + `systemd.path`).
* **Bridged Networking (`br0`):** The startup script dynamically detects the client's active physical NIC, creates a `br0` bridge, and generates a randomized MAC address for the VM to prevent LAN collisions.
* **Kiosk Mode & Auto-Shutdown:** Automatic console login on `tty1`, bare Xorg/Openbox startup without a desktop environment, and automatic host power-off once the virtual machine exits.

---

## Repository Structure

```text
pxe-vm-lab/
├── server/                    # Main Debian server configuration & automation
│   ├── dnsmasq.conf           # ProxyDHCP + TFTP (UEFI & iPXE chainloading)
│   ├── exports                # NFS share configuration (/srv/vms)
│   ├── generate-menu.sh       # Dynamic menu.ipxe generator scanning /srv/vms
│   ├── menu.ipxe              # Default/fallback iPXE boot menu script
│   └── setup-server.sh        # Automated server installation & deployment script
└── client-image/              # Client netboot image config for Debian live-build
    ├── build.sh               # Automated live-build script (outputs to ./output/)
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
1. Edit `server/dnsmasq.conf`, `server/generate-menu.sh`, and `server/exports` to match your server's IP address, subnet, and network interface name.
2. Run the automated setup script (installs `dnsmasq`, `nginx`, `nfs-kernel-server`, downloads `x86_64-efi/ipxe.efi`, and deploys configs):
   ```bash
   cd server
   chmod +x setup-server.sh generate-menu.sh
   sudo ./setup-server.sh
   ```

### 2. Building the Client Image (`live-build`)
1. Update the NFS server IP inside `client-image/config/includes.chroot/usr/local/bin/start-vm.sh` if needed.
2. Run the automated build script:
   ```bash
   cd client-image
   chmod +x build.sh
   ./build.sh
   ```
3. Copy the three generated artifacts from `client-image/output/` (`vmlinuz`, `initrd.img`, `filesystem.squashfs`) to `/var/www/html/kvm/` on the server.

### 3. Adding New Virtual Machines
1. Place any `.qcow2` virtual disk image (e.g., `debian_lab.qcow2`) into `/srv/vms/` on the server.
2. Regenerate the iPXE menu manually (or trigger it automatically via `systemd.path`):
   ```bash
   sudo ./server/generate-menu.sh /srv/vms /var/www/html/menu.ipxe
   ```