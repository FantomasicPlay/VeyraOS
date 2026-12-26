#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run veyra iso"; exit 1; }
cd "$(dirname "$0")/.."
command -v mkarchiso >/dev/null || { echo "Install archiso first"; exit 1; }
root=$PWD
tmp=$(mktemp -d /var/tmp/veyra-iso.XXXXXXXX)
cleanup(){
    if [[ $tmp == /var/tmp/veyra-iso.* ]] && ! findmnt -rn -o TARGET | grep -F "$tmp/" >/dev/null; then
        rm -rf --one-file-system -- "$tmp"
    else
        echo "Check mounts under $tmp"
    fi
}
trap cleanup EXIT
cp -a /usr/share/archiso/configs/releng "$tmp/profile"
live=$tmp/profile/airootfs
src=$live/opt/veyra
install -d "$live/root" "$src/boot" "$src/preview" "$live/usr/local/bin" "$root/out"
install -m644 ./*.qml ./Labels.js ./main.cpp ./*.hpp ./CMakeLists.txt ./Earth-Starlink.png ./devices.py ./diagnostics.py ./session.py ./veyra.py ./veyra-theme.py ./README.md "$src/"
install -m644 preview/hyprland.lua preview/genie.py "$src/preview/"
install -m644 boot/veyra.* boot/install.sh "$src/boot/"
install -m755 iso/install.sh "$live/usr/local/bin/veyra-install"
printf '\nfile_permissions["/usr/local/bin/veyra-install"]="0:0:755"\n' >> "$tmp/profile/profiledef.sh"
printf '\nVeyra OS 0.5 | UEFI VM | Type: veyra-install\n' >> "$live/etc/motd"
printf '\necho "Veyra OS 0.5 | Run: veyra-install"\n' >> "$live/root/.zlogin"
grep -qx dialog "$tmp/profile/packages.x86_64" || echo dialog >> "$tmp/profile/packages.x86_64"
mkarchiso -v -A "Veyra OS 0.5 VM" -L VEYRA_05 -w "$tmp/work" -o "$tmp/output" "$tmp/profile"
images=("$tmp/output/"*.iso)
[[ ${#images[@]} == 1 && -s "${images[0]}" ]]
install -m644 "${images[0]}" "$root/out/VeyraOS-0.5-x86_64.iso"
cd "$root/out"
sha256sum VeyraOS-0.5-x86_64.iso > VeyraOS-0.5-x86_64.iso.sha256
sha256sum -c VeyraOS-0.5-x86_64.iso.sha256
echo "$PWD/VeyraOS-0.5-x86_64.iso"
