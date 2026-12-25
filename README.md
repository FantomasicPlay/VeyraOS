# Orbita OS

## Установка оболочки на Arch Linux

Открой терминал в сеансе Hyprland или Labwc и выполни от обычного пользователя.

```bash
sudo pacman -Syu --needed git base-devel cmake ninja qt6-base qt6-declarative qt6-svg layer-shell-qt glib2 papirus-icon-theme swaybg wayland wayland-protocols wlr-protocols grim slurp wl-clipboard qt6ct python libxkbcommon networkmanager foot brightnessctl mako libnotify bluez bluez-utils blueman libpulse power-profiles-daemon &&
git clone https://github.com/FantomasicPlay/VeyraOS.git ~/VeyraOS &&
bash ~/VeyraOS/run.sh
```
