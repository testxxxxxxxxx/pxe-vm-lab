#!/bin/bash

set -ueo pipefail

if [ "$#" -lt 2 ]; then
	echo "Usage: $0 <vms_directory> <output_menu_file>"
    echo "Example: $0 /srv/vms /var/www/html/menu.ipxe"
	exit 1
fi

VMS_DIR="$1"
OUTPUT_FILE="$2"
SERVER_IP="192.168.1.90"

if [ ! -d "$VMS_DIR" ]; then 
	echo "Error: Directory '$VMS_DIR' not found!"
	exit 1
fi

update_file() {
	local vms_dir="$1"
	local out_file="$2"

	shopt -s nullglob
	local vm_files=("${vms_dir}"/*.qcow2)
	shopt  -u nullglob
	cat << 'EOF' > "$out_file"
#!ipxe

:start
menu vm Lab - Wybierz srodowisko
item --gap--             --- Maszyny Wirtualne (QEMU/KVM) ---
EOF
	if [ ${#vm_files[@]} -eq 0 ]; then
		echo "item --gap--             (Brak dostepnych maszyn w ${vms_dir})" >> "$out_file"
	else

		for filepath in "${vm_files[@]}"
		do
			#item debian_lab          Uruchom Debian Lab (debian_lab.qcow2)
			local filename=$(basename "$filepath")
			local vm_id="${filename%.*}"
			echo "item ${vm_id}        Uruchom ${vm_id} (${filename})" >> "$out_file"
		done
	fi

	cat << 'EOF' >> "$out_file"
item --gap--             --- System lokalny i narzedzia ---
item local               Start z dysku lokalnego
item shell               Konsola IPXE
item reboot              Restart komputera

choose --timeout 10000 --default local selected || goto start
goto ${selected}

EOF

	for filepath in "${vm_files[@]}"
	do
		local filename=$(basename "$filepath")
		local vm_id="${filename%.*}"
		cat << EOF >> "$out_file"
:${vm_id}
set base http://${SERVER_IP}/kvm
kernel \${base}/vmlinuz boot=live components fetch=\${base}/filesystem.squashfs vm=${filename}
initrd \${base}/initrd.img
boot

EOF
	done
	cat << 'EOF' >> "$out_file"
:local
exit

:shell
shell
goto start

:reboot
reboot
EOF	
}

update_file "$VMS_DIR" "$OUTPUT_FILE"
echo "Successfully generated ${OUTPUT_FILE} from ${VMS_DIR}"