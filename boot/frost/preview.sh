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
cp /usr/share/grub/unicode.pf2 "$base/fonts/"
grub-mkfont -n Veyra -s 19 -r 0x20-0x7e,0x400-0x4ff -o "$out/veyra.pf2" /usr/share/fonts/TTF/DejaVuSans.ttf

svg() {
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s">%s</svg>' "$2" "$3" "$4" |
        rsvg-convert -o "$out/$1.png"
}
wing='<defs><linearGradient id="w" x1="0%" y1="100%" x2="100%" y2="0%"><stop stop-color="#39ffe9"/><stop offset=".54" stop-color="#57aaff"/><stop offset="1" stop-color="#e8a7ff"/></linearGradient></defs>
<path fill="url(#w)" d="M1 33C8 3 28 14 39 1C32 23 13 13 1 33M4 33C14 19 24 24 34 17C26 31 16 24 4 33"/>'
svg brand 240 66 '<g transform="translate(0 1) scale(1.89)">'"$wing"'</g>
<text transform="translate(87 49) scale(.86 1)" fill="#fafbff" font-family="DejaVu Sans" font-weight="bold" font-size="37" letter-spacing="-1.7">Veyra OS</text>'
svg icons/veyra 36 36 '<g transform="translate(0 3) scale(.9)">'"$wing"'</g>'
cp "$out/icons/veyra.png" "$out/icons/arch.png"
svg icons/windows 36 36 '<path fill="#e2e8f4" d="M2 2h14.5v14.5H2zm17.5 0H34v14.5H19.5zM2 19.5h14.5V34H2zm17.5 0H34V34H19.5z"/>'
svg keys 280 32 '<g fill="#e2e9fa" font-family="DejaVu Sans" font-size="14">
<text x="18" y="21">↑↓</text><text x="56" y="21">Выбор</text>
<text x="136" y="21">Enter</text><text x="187" y="21">Загрузить</text></g>'
svg panel 394 158 '<defs><linearGradient id="bg" x2="100%" y2="65%">
<stop stop-color="#172336"/><stop offset="1" stop-color="#0b1222"/></linearGradient></defs>
<rect x=".5" y=".5" width="393" height="157" rx="19" fill="url(#bg)" stroke="#ffffff" stroke-opacity=".055"/>'

# Each row is 68 px high (11 + 46 + 11). Matching transparent
# tiles keep the text and icons in place when selection changes.
row='<rect x=".75" y=".75" width="370.5" height="66.5" rx="11" fill="#8496de" fill-opacity=".19" stroke="#99a5c9" stroke-opacity=".85" stroke-width="1.5"/>
<path d="M345 31l4 4-4 4" fill="none" stroke="#fff" stroke-width="2"/>'
tile() {
    svg "focus_$1" "$4" "$5" "<g transform='translate(-$2 -$3)'>$row</g>"
    svg "idle_$1" "$4" "$5" '<rect width="100%" height="100%" opacity="0"/>'
}
#                x   y   w   h
tile nw          0   0  21  11
tile n          21   0 311  11
tile ne        332   0  40  11
tile w           0  11  21  46
tile c          21  11 311  46
tile e         332  11  40  46
tile sw          0  57  21  11
tile s          21  57 311  11
tile se        332  57  40  11
grub-mkrescue -d /usr/lib/grub/i386-pc -o "$tmp/frost.iso" "$tmp/disc"
qemu-system-x86_64 -m 256 -vga std -display gtk -nic none -boot d -cdrom "$tmp/frost.iso" -no-reboot
