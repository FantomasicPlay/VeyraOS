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
cp theme.txt "$out/"
cp ../../Earth-Starlink.png "$out/earth.png"
cp /usr/share/grub/unicode.pf2 "$base/fonts/"
grub-mkfont -n Veyra -s 20 -r 0x20-0x7e,0x400-0x4ff -o "$out/veyra.pf2" /usr/share/fonts/TTF/DejaVuSans.ttf

svg() {
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s">%s</svg>' "$2" "$3" "$4" |
        rsvg-convert -o "$out/$1.png"
}
wing='<defs><linearGradient id="w" x1="0%" y1="100%" x2="100%" y2="0%"><stop stop-color="#39ffe9"/><stop offset=".54" stop-color="#57aaff"/><stop offset="1" stop-color="#e8a7ff"/></linearGradient></defs>
<path fill="url(#w)" d="M1 33C8 3 28 14 39 1C32 23 13 13 1 33M4 33C14 19 24 24 34 17C26 31 16 24 4 33"/>'
svg brand 296 68 '<rect width="296" height="68" rx="18" fill="#060d20" opacity=".64"/><g transform="translate(24 10) scale(1.38)">'"$wing"'</g><text x="94" y="46" fill="white" font-family="DejaVu Sans" font-size="36">Veyra OS</text>'
svg icons/veyra 32 32 '<g transform="translate(0 2) scale(.8)">'"$wing"'</g>'
cp "$out/icons/veyra.png" "$out/icons/arch.png"
svg icons/windows 32 32 '<path fill="#a5d6ff" d="M2 2h13v13H2zm15 0h13v13H17zM2 17h13v13H2zm15 0h13v13H17z"/>'
svg keys 360 36 '<rect width="360" height="36" rx="14" fill="#050c1b" opacity=".8"/><text x="180" y="24" text-anchor="middle" fill="#e1e9fa" font-family="DejaVu Sans" font-size="16">↑ ↓   Выбор             Enter   Загрузить</text>'

# GRUB stretches the centre and the edges independently.
tiles() {
    local prefix=$1 r=$2 color=$3 alpha=$4 x y i j size=$((2*$2+1))
    local -a pos=(0 "$r" "$((r+1))") span=("$r" 1 "$r") part=(nw n ne w c e sw s se)
    for j in 0 1 2; do
        for i in 0 1 2; do
            x=${pos[i]}; y=${pos[j]}
            svg "${prefix}_${part[j*3+i]}" "${span[i]}" "${span[j]}" "<rect x='-$x' y='-$y' width='$size' height='$size' rx='$r' fill='$color' fill-opacity='$alpha'/>"
        done
    done
}
tiles frost 12 '#091326' .88
tiles focus 8 '#827cdc' .58
grub-mkrescue -d /usr/lib/grub/i386-pc -o "$tmp/frost.iso" "$tmp/disc"
qemu-system-x86_64 -m 256 -vga std -display gtk -nic none -boot d -cdrom "$tmp/frost.iso" -no-reboot
