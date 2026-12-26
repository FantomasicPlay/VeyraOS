#!/usr/bin/env bash
# Interactive NET installer. Only one new, empty virtual hard disk is accepted.
set -euo pipefail
export LANG=C.UTF-8
die(){ echo "$*" >&2; exit 1; }
[[ $EUID == 0 && -d /run/archiso && -d /sys/firmware/efi ]] || die "Boot the Veyra ISO in UEFI mode."
vm=$(systemd-detect-virt --vm) || die "Virtual machines only."
case "$vm" in oracle|vmware|kvm|qemu|microsoft|parallels) ;; *) die "Unsupported VM: $vm";; esac
setfont cyr-sun16 || true
ui(){ dialog --stdout --backtitle "Veyra OS 0.5    /    $vm    /    UEFI" "$@"; }
ui --title "1 / 6    Veyra OS" --msgbox "Установка Arch Linux с рабочим столом Veyra. Нужны интернет и один новый пустой виртуальный диск от 24 ГиБ. Не подключай физические диски." 11 66
curl -fsS --max-time 25 https://archlinux.org/ -o /dev/null || die "Check NAT and DNS. Run veyra-install again."
mapfile -t disks < <(lsblk -dnpo NAME,TYPE | awk '$2=="disk"{print $1}')
[[ ${#disks[@]} == 1 ]] || die "Attach exactly one empty virtual disk."
disk=${disks[0]}
[[ $disk =~ ^/dev/(sd[a-z]|vd[a-z]|nvme[0-9]+n[0-9]+)$ ]] || die "Unsupported disk."
check_disk(){
    [[ $(blockdev --getro "$disk") == 0 && $(blockdev --getsize64 "$disk") -ge 25769803776 ]] || die "Need a writable disk of at least 24 GiB."
    local nodes sigs
    nodes=$(lsblk -npro NAME "$disk") || die "Cannot read disk"
    sigs=$(wipefs -n --noheadings --output TYPE "$disk") || die "Cannot inspect signatures"
    [[ $nodes == "$disk" && -z $sigs ]] || die "Existing partitions or data signatures. Refusing installation."
    if findmnt -rn -S "$disk" >/dev/null || mountpoint -q /mnt; then die "Disk or target mounted."; fi
}
check_disk
info=$(lsblk -dnpo NAME,SIZE,MODEL "$disk")
ui --title "2 / 6    Виртуальный диск" --msgbox "$info\n\nРазметка GPT. Для EFI выделяется 1 ГиБ, остальное занимает ext4." 11 68
user=$(ui --title "3 / 6    Пользователь" --inputbox "Логин латиницей" 9 56 orbita)
[[ $user =~ ^[a-z][a-z0-9_]{0,20}$ ]] || die "Invalid login"
if getent passwd "$user" >/dev/null; then die "Reserved login"; fi
zone=$(ui --title "4 / 6    Часовой пояс" --menu "Выбери часовой пояс" 12 60 3 Europe/Moscow Москва Europe/Amsterdam Амстердам UTC UTC)
answer=$(ui --title "5 / 6    Подтверждение" --inputbox "Диск $info будет отформатирован. Все данные на нём будут потеряны. Для установки введи INSTALL." 12 68)
[[ $answer == INSTALL ]] || die "Cancelled"
clear
check_disk
printf 'label: gpt\nsize=1GiB, type=U\ntype=L\n' | sfdisk "$disk"
udevadm settle
p=$disk
if [[ $disk == *[0-9] ]]; then p=${disk}p; fi
mkfs.fat -F32 "${p}1"
mkfs.ext4 -L VEYRA "${p}2"
mount "${p}2" /mnt
trap 'umount -R /mnt' EXIT
mount --mkdir "${p}1" /mnt/efi
pacstrap -K /mnt base linux linux-firmware mkinitcpio grub efibootmgr sudo nano networkmanager \
    base-devel git cmake ninja qt6-base qt6-declarative qt6-svg layer-shell-qt glib2 labwc foot mesa \
    xorg-xwayland pcmanfm-qt qt6ct lxqt-policykit papirus-icon-theme swaybg ntfs-3g exfatprogs gvfs udisks2 \
    wayland wayland-protocols wlr-protocols libxkbcommon python ttf-dejavu \
    libpulse power-profiles-daemon pipewire-audio pipewire-pulse wireplumber rtkit blueman bluez bluez-utils brightnessctl \
    mako libnotify grim slurp wl-clipboard plymouth librsvg
genfstab -U /mnt > /mnt/etc/fstab
cp -a /opt/veyra /mnt/opt/
arch-chroot /mnt /bin/bash -se -- "$user" "$zone" <<'SETUP'
set -eu
user=$1
ln -sf "/usr/share/zoneinfo/$2" /etc/localtime
echo veyra-vm > /etc/hostname
sed -i -E 's/^#((ru_RU|en_US)\.UTF-8 UTF-8)/\1/' /etc/locale.gen
locale-gen
echo LANG=ru_RU.UTF-8 > /etc/locale.conf
echo FONT=cyr-sun16 > /etc/vconsole.conf
systemctl enable NetworkManager bluetooth
useradd -m -G wheel -s /bin/bash "$user"
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/veyra
chmod 440 /etc/sudoers.d/veyra
visudo -c
home=/home/$user
cp -r /opt/veyra "$home/VeyraOS"
mkdir -p "$home/.config/labwc"
printf 'XKB_DEFAULT_LAYOUT=us,ru\nXKB_DEFAULT_OPTIONS=grp:alt_shift_toggle\n' > "$home/.config/labwc/environment"
printf '\nif [ "$(tty)" = /dev/tty1 ] && [ -z "$WAYLAND_DISPLAY" ]; then labwc && exit 0; exec env WLR_RENDERER=pixman QT_QUICK_BACKEND=software labwc; fi\n' >> "$home/.bash_profile"
chown -R "$user:$user" "$home"
cd "$home/VeyraOS"
runuser -u "$user" -- cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
runuser -u "$user" -- cmake --build build -j 2
runuser -u "$user" -- python3 veyra-theme.py
grub-install --target=x86_64-efi --efi-directory=/efi --removable --no-nvram
grub-mkconfig -o /boot/grub/grub.cfg
bash boot/install.sh
SETUP
echo "Set a password for $user"
until arch-chroot /mnt passwd "$user"; do echo "Try again"; done
ui --title "6 / 6    Готово" --msgbox "Veyra OS установлена. Выключи виртуальную машину командой poweroff, извлеки ISO и запусти ВМ. Войди как $user на первом терминале." 11 66
clear
