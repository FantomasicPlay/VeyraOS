#!/usr/bin/env bash
# Existing unencrypted Arch Linux, GRUB and mkinitcpio. Does not install a bootloader.
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID == 0 ]] || exit 1
backup=/var/lib/veyra/splash-original
theme=/usr/share/plymouth/themes/veyra
cfg=/boot/grub/grub.cfg
defaults=/etc/default/grub
init=/etc/mkinitcpio.conf
ply=/etc/plymouth/plymouthd.conf
for cmd in mkinitcpio grub-mkconfig grub-script-check plymouth-set-default-theme rsvg-convert python3; do
    command -v "$cmd" >/dev/null || { echo "Missing: $cmd"; exit 1; }
done
[[ -s $cfg && -s $defaults && -s $init && -s /boot/vmlinuz-linux ]] || { echo "Check /boot, GRUB and mkinitcpio"; exit 1; }
restore(){
    cp -a "$backup/grub" "$defaults"
    cp -a "$backup/mkinitcpio.conf" "$init"
    if [[ -e "$backup/plymouthd.conf" ]]; then
        cp -a "$backup/plymouthd.conf" "$ply"
    else
        rm -f "$ply"
    fi
}
generate(){
    grub-mkconfig -o "$cfg.veyra-next" &&
    grub-script-check "$cfg.veyra-next" &&
    grep -q 'vmlinuz-linux' "$cfg.veyra-next" &&
    { ! grep -qi 'bootmgfw.efi' "$cfg" || grep -qi 'bootmgfw.efi' "$cfg.veyra-next"; }
}
if [[ ${1:-} == --undo ]]; then
    [[ -s "$backup/active" ]] || { echo "No active Veyra splash"; exit 1; }
    (cd "$backup" && sha256sum --check applied.sha256) || { echo "Settings changed, see $backup"; exit 1; }
    restore
    generate
    mkinitcpio -P
    mv "$cfg.veyra-next" "$cfg"
    mv "$backup" "$backup.restored-$(date +%s)"
    exit
fi
[[ ! -e $backup ]] || { echo "Backup exists: $backup"; exit 1; }
[[ $(df -Pk /boot | awk 'END {print $4}') -ge 524288 ]] || { echo "Need 512 MiB available under /boot"; exit 1; }
if lsblk -nro TYPE | grep -qx crypt; then echo "Encrypted devices: manual Plymouth setup required"; exit 1; fi
install -d "$theme"
install -m644 veyra.plymouth veyra.script "$theme/"
rsvg-convert veyra.svg -o "$theme/logo.png"
install -d -m700 "$backup"
cp -a "$cfg" "$defaults" "$init" "$backup/"
if [[ -f $ply ]]; then cp -a "$ply" "$backup/"; fi
rollback(){
    trap - ERR
    restore
    if [[ -f "$backup/rebuild" ]]; then mkinitcpio -P || echo "Check initramfs before reboot!"; fi
    echo "Installation failed. Original files: $backup"
    exit 1
}
trap rollback ERR
python3 - <<'PY'
import re
from pathlib import Path
p=Path("/etc/mkinitcpio.conf")
s=p.read_text()
lines=list(re.finditer(r"^HOOKS=\(([^)]*)\)",s,re.M))
if len(lines)!=1: raise RuntimeError("Expected one HOOKS array")
m=lines[0]
hooks=m[1].split()
if not set(hooks).intersection({"systemd","udev"}) or set(hooks).intersection({"encrypt","sd-encrypt"}):
    raise RuntimeError("Unsupported boot hooks")
if "plymouth" not in hooks:
    hooks.insert(hooks.index("systemd" if "systemd" in hooks else "udev")+1,"plymouth")
    p.write_text(s[:m.start()]+"HOOKS=("+" ".join(hooks)+")"+s[m.end():])
p=Path("/etc/default/grub")
with p.open("a") as out:
    out.write('\n# Veyra Orbit\nGRUB_CMDLINE_LINUX_DEFAULT="$GRUB_CMDLINE_LINUX_DEFAULT quiet splash"\n')
PY
plymouth-set-default-theme veyra
generate || rollback
grep -Eq 'vmlinuz-linux.*splash' "$cfg.veyra-next"
touch "$backup/rebuild"
mkinitcpio -P
sha256sum "$defaults" "$init" "$ply" > "$backup/applied.sha256"
echo installed > "$backup/active"
mv "$cfg.veyra-next" "$cfg"
trap - ERR
echo "Veyra splash installed. Undo: veyra splash --undo"
