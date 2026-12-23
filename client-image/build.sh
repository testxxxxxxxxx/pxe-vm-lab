#!/bin/bash

set -ueo pipefail

if ! command -v lb &> /dev/null; then
    echo "Error: 'live-build' is not installed."
    echo "Install it using: sudo apt update && sudo apt install -y live-build"
    exit 1
fi

if [ -d "chroot" ] || [ -d ".build" ]; then
    echo "Cleaning previous build..."
    sudo lb clean
fi

echo "Configuring live-build..."
lb config --distribution bookworm --binary-images netboot --security false --apt-indices false --linux-packages none --bootappend-live "boot=live components quiet splash"

echo "Building netboot image..."
sudo lb build

echo "Collecting output artifacts..."
mkdir -p output
cp chroot/boot/vmlinuz-* output/vmlinuz
cp chroot/boot/initrd.img-* output/initrd.img
cp binary/live/filesystem.squashfs output/filesystem.squashfs

echo "Done! Ready files are in ./output/ (vmlinuz, initrd.img, filesystem.squashfs)"