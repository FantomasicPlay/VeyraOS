#!/usr/bin/env python3
"""Veyra Shell updater. Run from a terminal inside Labwc."""
import os
from pathlib import Path
import shutil
import signal
import subprocess as sp
import sys
import time

ROOT = Path(__file__).resolve().parent
BIN = ROOT / "build/veyra"
WALL = str(ROOT / "Earth-Starlink.png")
LOG = ROOT / "build/veyra.log"


def run(*args):
    sp.run(args, cwd=ROOT, check=True)


def owned(pid, wallpaper=False):
    proc = Path("/proc") / str(pid)
    try:
        if proc.stat().st_uid != os.getuid():
            return False
        exe = os.readlink(proc / "exe").removesuffix(" (deleted)")
        if not wallpaper:
            return exe == str(BIN)
        argv = (proc / "cmdline").read_bytes().split(b"\0")
        return Path(exe).name == "swaybg" and argv[1:3] == [b"-i", os.fsencode(WALL)]
    except OSError:
        return False


def stop_previous():
    for wallpaper in (False, True):
        for proc in Path("/proc").iterdir():
            if not proc.name.isdecimal():
                continue
            pid = int(proc.name)
            if not owned(pid, wallpaper):
                continue
            try:
                os.kill(pid, signal.SIGTERM)
            except ProcessLookupError:
                continue
            for _ in range(60):
                if not owned(pid, wallpaper):
                    break
                time.sleep(0.05)
            else:
                sys.exit(f"Процесс {pid} не завершился. Повторный запуск отменён.")


def start():
    with LOG.open("w") as log:
        def spawn(*args):
            return sp.Popen(args, cwd=ROOT, start_new_session=True,
                            stdin=sp.DEVNULL, stdout=log, stderr=sp.STDOUT)
        shell = spawn(str(BIN))
        time.sleep(1)
        if shell.poll() is not None:
            sys.exit(f"Veyra завершилась при запуске. Проверь {LOG}")
        if shutil.which("swaybg"):
            spawn("swaybg", "-i", WALL, "-m", "fill")
    print(f"Veyra запущена, PID {shell.pid}")


def update():
    if sp.check_output(["git", "branch", "--show-current"], cwd=ROOT).strip() != b"main":
        sys.exit("Обновление доступно только в ветке main.")
    run("git", "pull", "--ff-only", "origin", "main")
    run("cmake", "-S", ".", "-B", "build", "-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release")
    run("cmake", "--build", "build", "-j", "2")
    if not BIN.is_file() or not os.access(BIN, os.X_OK):
        sys.exit("Нет исполняемого файла build/veyra.")
    run(sys.executable, "veyra-theme.py")
    stop_previous()
    start()


def main():
    if sys.argv[1:] in (["splash"],["splash","--undo"],["iso"]):
        script="iso/build.sh" if sys.argv[1]=="iso" else "boot/install.sh"
        run("sudo","bash",str(ROOT/script),*sys.argv[2:])
        return
    if sys.argv[1:] != ["update"]:
        sys.exit("Использование: veyra update | splash [--undo] | iso")
    if os.geteuid() == 0 or not os.getenv("WAYLAND_DISPLAY"):
        sys.exit("Запусти в терминале Labwc без sudo.")
    import fcntl
    with (Path(os.environ["XDG_RUNTIME_DIR"]) / "veyra-update.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            sys.exit("Обновление уже выполняется.")
        try:
            update()
        except (OSError, sp.CalledProcessError) as err:
            sys.exit(f"Ошибка обновления: {err}")


if __name__ == "__main__":
    main()
