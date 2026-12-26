#!/usr/bin/env bash
set -euo pipefail
for s in iso/*.sh boot/*.sh; do bash -n "$s"; done
pacman -Syu --noconfirm --needed archiso cmake ninja qt6-base qt6-declarative qt6-svg \
    layer-shell-qt wayland wayland-protocols wlr-protocols libxkbcommon glib2 labwc mesa \
    python dbus ttf-dejavu squashfs-tools
cmake -S . -B /tmp/build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build /tmp/build -j2
c++ -std=c++20 -fPIC test_pins.cpp -o /tmp/test-pins $(pkg-config --cflags --libs Qt6Core)
/tmp/test-pins
# Headless Labwc needs no realtime scheduling. Run a plain copy without
# file capabilities that Docker's default capability set cannot grant.
install -m755 /usr/bin/labwc /tmp/labwc-headless
useradd -m tester
install -d -m700 -o tester /tmp/runtime
cat >/tmp/check <<'END'
#!/bin/bash
set -e
/tmp/build/veyra --check-ui
touch /tmp/runtime/ui-ok
END
chmod 755 /tmp/check
timeout 45 runuser -u tester -- env XDG_RUNTIME_DIR=/tmp/runtime WLR_BACKENDS=headless \
    WLR_RENDERER=pixman QT_QUICK_BACKEND=software QT_QPA_PLATFORM=wayland \
    dbus-run-session -- /tmp/labwc-headless -S /tmp/check
test -f /tmp/runtime/ui-ok
if [[ ${1:-} == --ui-only ]]; then exit 0; fi
bash iso/build.sh
xorriso -indev out/VeyraOS-0.5-x86_64.iso -report_el_torito plain > /tmp/boot-report
grep UEFI /tmp/boot-report
xorriso -osirrox on -indev out/VeyraOS-0.5-x86_64.iso -extract /arch/x86_64/airootfs.sfs /tmp/root.sfs
unsquashfs -cat /tmp/root.sfs usr/local/bin/veyra-install | cmp - iso/install.sh
