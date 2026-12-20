#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
for tool in grub-mkrescue grub-mkfont grub-script-check xorriso rsvg-convert qemu-system-x86_64; do
    command -v "$tool" >/dev/null || { echo "Missing: $tool"; exit 1; }
done
grub-script-check demo.cfg
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
base="$tmp/disc/boot/grub"
out="$base/themes/frost"
mkdir -p "$out/icons" "$base/fonts"
cp demo.cfg "$base/grub.cfg"
cp /usr/share/grub/unicode.pf2 "$base/fonts/"
bash assets.sh "$out"
grub-mkrescue -d /usr/lib/grub/i386-pc -o "$tmp/frost.iso" "$tmp/disc"
qemu-system-x86_64 -m 256 -vga std -display gtk -nic none -boot d -cdrom "$tmp/frost.iso" -no-reboot
