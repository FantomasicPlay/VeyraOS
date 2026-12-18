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
BUILD_ID = PLUGIN.with_suffix(".build")


def install():
    active = bool(os.getenv("HYPRLAND_INSTANCE_SIGNATURE"))
    missing = [command for command in ("git", "make", "g++", "pkg-config", "Hyprland", "hyprctl")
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
    version = sp.check_output(["pkg-config", "--modversion", "hyprland"], text=True).strip()
    if not re.match(r"^v?0\.56\.2(?:$|[-+])", version):
        reason = (f"Genie 1.5.2 проверен с Hyprland 0.56.2. Установлена версия {version}. "
                  "Для неё нужна адаптация плагина к API Hyprland.")
        if "--update" in sys.argv:
            print(reason)
            return
        sys.exit(reason)
    executable = Path(shutil.which("Hyprland")).stat()
    stamp = f"{REVISION} {executable.st_size} {executable.st_mtime_ns}\n"
    if PLUGIN.is_file() and BUILD_ID.is_file() and BUILD_ID.read_text() == stamp:
        if active:
            load_plugin()
        return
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
        if active and PLUGIN.exists():
            sp.run(["hyprctl", "plugin", "unload", str(PLUGIN)], capture_output=True, timeout=5)
        pending_stamp = Path(tmp) / "genie.build"
        pending_stamp.write_text(stamp)
        os.replace(Path(tmp) / "genie.so", PLUGIN)
        os.replace(pending_stamp, BUILD_ID)
    if active:
        load_plugin()
    else:
        print("Genie собран и загрузится при входе в Hyprland.")


def load_plugin():
    previous = sp.run(["hyprctl", "genie", "ping"], capture_output=True, text=True, timeout=5)
    if previous.stdout.strip().startswith("ok genie"):
        return
    print("Genie — загрузка плагина в Hyprland", flush=True)
    result = sp.run(["hyprctl", "plugin", "load", str(PLUGIN)], capture_output=True, text=True, timeout=5)
    live = sp.run(["hyprctl", "genie", "ping"], capture_output=True, text=True, timeout=5)
    if not live.stdout.strip().startswith("ok genie"):
        BUILD_ID.unlink(missing_ok=True)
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
        if sys.argv[1:] in (["install"], ["install", "--update"]):
            install()
        elif len(sys.argv) == 7 and sys.argv[1] == "click":
            sys.exit(0 if click(*sys.argv[2:]) else 1)
        else:
            sys.exit(1)
    except (OSError, ValueError, KeyError, TypeError, sp.SubprocessError) as err:
        sys.exit(str(err))
