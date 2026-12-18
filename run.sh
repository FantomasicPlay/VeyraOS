#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [[ -z "${WAYLAND_DISPLAY:-}" || $EUID -eq 0 ]]; then
    echo "Запусти из терминала Labwc от обычного пользователя."
    exit 1
fi
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j 2
if command -v swaybg >/dev/null; then
    swaybg -i "$PWD/Earth-Starlink.png" -m fill &
    wallpaper=$!
    trap 'kill "$wallpaper" 2>/dev/null || true' EXIT
else
    echo "Для обоев установи swaybg"
fi
./build/veyra
