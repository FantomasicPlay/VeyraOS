"""Build the optional Genie plugin and route Veyra dock clicks to its IPC."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp
import sys
import tempfile

UPSTREAM = "https://github.com/parasharkhangembam-ctrl/hypr-genie.git"
REVISION = "1cf9d19c3e5add8b0ad1e63b15f99263963baee8"
DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
PLUGIN = DATA / "veyra/genie.so"


def install():
    if not os.getenv("HYPRLAND_INSTANCE_SIGNATURE"):
        sys.exit("Запусти veyra genie в сеансе Hyprland.")
    missing = [command for command in ("git", "make", "g++", "pkg-config", "hyprctl")
               if not shutil.which(command)]
    if missing:
        sys.exit("Genie — не найдены инструменты: " + ", ".join(missing))
    result = sp.run(["pkg-config", "--print-errors", "--exists",
                     "hyprland", "pixman-1", "libdrm", "pangocairo",
                     "libinput", "wayland-server", "xkbcommon"],
                    capture_output=True, text=True)
    if result.returncode:
        sys.exit("Genie — не найдены зависимости сборки:\n" +
                 (result.stderr.strip() or result.stdout.strip()))
    PLUGIN.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=PLUGIN.parent) as tmp:
        def git(*args):
            sp.run(["git", "-C", tmp, *args], check=True)

        print("Genie — загрузка исходников", flush=True)
        git("init", "--quiet")
        git("fetch", "--depth=1", UPSTREAM, REVISION)
        git("checkout", "--detach", REVISION)
        print("Genie — проверка и сборка", flush=True)
        sp.run(["make", "test"], cwd=tmp, check=True)
        sp.run(["make"], cwd=tmp, check=True)
        if PLUGIN.exists():
            sp.run(["hyprctl", "plugin", "unload", str(PLUGIN)], capture_output=True)
        os.replace(Path(tmp) / "genie.so", PLUGIN)
    print("Genie — загрузка плагина в Hyprland", flush=True)
    result = sp.run(["hyprctl", "plugin", "load", str(PLUGIN)], capture_output=True, text=True)
    if result.returncode or result.stdout.strip() != "ok":
        PLUGIN.unlink(missing_ok=True)
        sys.exit(result.stderr.strip() or result.stdout.strip() or "Genie не загрузился.")
    print("Genie включён. Нажми на иконку открытого окна на панели Veyra.")


def key(value):
    return value.casefold().removesuffix(".desktop")


def ipc(*args):
    return sp.check_output(["hyprctl", *args], text=True, timeout=1.5)


def click(app, title, action, x, y):
    if not PLUGIN.is_file() or not ipc("genie", "ping").startswith("ok"):
        return False

    outputs = json.loads(ipc("-j", "layers"))
    panels = [
        layer for layers in outputs.values() for level in layers["levels"].values()
        for layer in level if layer["namespace"] == "veyra-panel" and layer["w"] > 0
    ]
    if len(panels) != 1:
        return False
    panel = panels[0]
    matches = [
        win for win in json.loads(ipc("-j", "clients")) if win["title"] == title
        and key(app) in (key(win["class"]), key(win["initialClass"]))
    ]
    if len(matches) != 1:
        return False

    window = matches[0]
    address = window["address"]
    if not re.fullmatch(r"0x[0-9a-fA-F]+", address):
        return False
    minimized = window["workspace"]["name"] == "special:minimized"
    if minimized:
        verb = "restore"
    elif action == "minimize" and not window["fullscreen"]:
        verb = "minimize"
    else:
        return False
    rect = (panel["x"] + int(x) - 18, panel["y"] + int(y) - 18, 36, 36)
    try:
        return ipc("genie", verb, address, *map(str, rect)).startswith("ok")
    except sp.TimeoutExpired:
        # A dispatched animation can still complete after a reply timeout.
        return True


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["install"]:
            install()
        elif len(sys.argv) == 7 and sys.argv[1] == "click":
            sys.exit(0 if click(*sys.argv[2:]) else 1)
        else:
            sys.exit(1)
    except (OSError, ValueError, KeyError, TypeError, sp.SubprocessError) as err:
        sys.exit(str(err))
