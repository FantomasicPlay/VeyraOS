#!/usr/bin/env bash
set -euo pipefail
for s in iso/*.sh boot/*.sh; do bash -n "$s"; done
pacman -Syu --noconfirm --needed archiso cmake ninja qt6-base qt6-declarative qt6-svg \
    layer-shell-qt wayland wayland-protocols wlr-protocols libxkbcommon glib2 labwc mesa \
    python dbus ttf-dejavu squashfs-tools
if [[ ${1:-} != --session-check ]]; then
    cmake -S . -B /tmp/build -G Ninja -DCMAKE_BUILD_TYPE=Release -DORBITA_TESTS=ON
    cmake --build /tmp/build -j2
    ctest --test-dir /tmp/build --output-on-failure
fi
# Headless Labwc needs no realtime scheduling. Run a plain copy without
# file capabilities that Docker's default capability set cannot grant.
install -m755 /usr/bin/labwc /tmp/labwc-headless
useradd -m tester
install -d -m700 -o tester /tmp/runtime
cat >/tmp/check <<'END'
#!/bin/bash
set -e
if [[ $ORBITA_CI_MODE == --session-check ]]; then
    python3 -I -X utf8 - < /tmp/orbita-session.py
else
    /tmp/build/veyra --check-ui
fi
touch /tmp/runtime/ui-ok
END
chmod 755 /tmp/check
timeout 600 runuser -u tester -- env ORBITA_CI_MODE="${1:-}" XDG_RUNTIME_DIR=/tmp/runtime WLR_BACKENDS=headless \
    WLR_RENDERER=pixman QT_QUICK_BACKEND=software QT_QPA_PLATFORM=wayland \
    dbus-run-session -- /tmp/labwc-headless -S /tmp/check
test -f /tmp/runtime/ui-ok
if [[ ${1:-} == --ui-only || ${1:-} == --session-check ]]; then exit 0; fi
bash iso/build.sh
xorriso -indev out/VeyraOS-0.5-x86_64.iso -report_el_torito plain > /tmp/boot-report
grep UEFI /tmp/boot-report
xorriso -osirrox on -indev out/VeyraOS-0.5-x86_64.iso -extract /arch/x86_64/airootfs.sfs /tmp/root.sfs
unsquashfs -cat /tmp/root.sfs usr/local/bin/veyra-install | cmp - iso/install.sh
