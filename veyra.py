#!/usr/bin/env python3
"""Veyra Shell updater. Run from a terminal inside Labwc."""
import os
from pathlib import Path
import shutil
import shlex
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
        if shutil.which("systemctl") and shutil.which("wpctl"):
            for unit in ("pipewire.socket", "pipewire-pulse.socket", "wireplumber.service"):
                sp.run(["systemctl", "--user", "--no-block", "start", unit],
                       stdout=log, stderr=sp.STDOUT, check=False)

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
    run(sys.executable, "veyra-theme.py", "--update")
    stop_previous()
    start()


LOGIN = b"""
# >>> Veyra tty1 >>>
if [[ $- == *i* && -z ${SSH_CONNECTION:-} && -z ${DISPLAY:-} && -z ${WAYLAND_DISPLAY:-} ]] &&
   [[ $(tty) == /dev/tty1 ]] && command -v labwc >/dev/null; then
    exec labwc
fi
# <<< Veyra tty1 <<<
"""

# Preserve the original managed block for upgrades from 0.5.
LABWC_LOGIN = LOGIN.replace(b"    exec labwc", b"    exec labwc # Veyra classic")
GLASS_LOGIN = LOGIN.replace(
    b"    exec labwc",
    b"    python3 " + os.fsencode(shlex.quote(str(ROOT / "veyra.py"))) +
    b" glass-preview && exit 0\n    exec labwc",
)


def prepare_glass():
    packages = {"start-hyprland": "hyprland", "foot": "foot", "swaybg": "swaybg"}
    missing = [pkg for cmd, pkg in packages.items() if not shutil.which(cmd)]
    if missing:
        print("Для стекла нужны пакеты:", *missing, flush=True)
        run("sudo", "pacman", "-S", "--needed", *missing)
    if not all(shutil.which(cmd) for cmd in packages) or not (ROOT / "preview/hyprland.lua").is_file():
        sys.exit("Проверь установку Hyprland и файл preview/hyprland.lua.")
    if os.getenv("WAYLAND_DISPLAY"):
        run(str(BIN), "--check-ui")


def migrate_glass():
    profile = Path.home() / ".bash_profile"
    current = profile.read_bytes() if profile.is_file() and not profile.is_symlink() else b""
    if LOGIN in current:
        login(mode="glass")
        current = profile.read_bytes()
    if GLASS_LOGIN in current or os.getenv("VEYRA_GLASS_PREVIEW"):
        prepare_genie()


def prepare_genie():
    result = sp.run([sys.executable, "preview/genie.py", "install", "--update"], cwd=ROOT, check=False)
    if result.returncode:
        print("Genie пока недоступен. Обновление рабочего стола продолжается.", flush=True)


def login(undo=False, mode=None):
    import re, tempfile
    if os.geteuid()==0 or Path(os.environ.get("SHELL","")).name!="bash":
        sys.exit("Запусти от обычного пользователя с Bash.")
    profile=Path.home()/".bash_profile"
    if profile.is_symlink() or not profile.is_file() or profile.stat().st_uid!=os.getuid():
        sys.exit("Нужен обычный файл ~/.bash_profile текущего пользователя.")
    old=profile.read_bytes()
    managed = [block for block in (LOGIN, LABWC_LOGIN, GLASS_LOGIN) if block in old]
    if managed:
        if len(managed) != 1 or old.count(b"# >>> Veyra tty1 >>>") != 1:
            sys.exit("Найдено несколько блоков Veyra. Проверь ~/.bash_profile.")
        current = managed[0]
        if undo:
            replacement = b""
        elif mode == "glass":
            replacement = GLASS_LOGIN
        elif mode == "classic":
            replacement = LABWC_LOGIN
        else:
            print("Автозапуск уже включён.")
            return
        if current == replacement:
            print("Этот вариант уже выбран.")
            return
        new = old.replace(current, replacement, 1)
    elif b"Veyra tty1" in old:
        sys.exit("Блок Veyra изменён вручную. Проверь ~/.bash_profile.")
    elif mode == "classic":
        print("Автозапуск Hyprland не настроен.")
        return
    elif undo:
        print("Автозапуск уже отключён.")
        return
    else:
        if re.search(rb"(?m)^[^#\n]*\b(labwc|startx|sway|Hyprland|startplasma-wayland)\b",old):
            sys.exit("В ~/.bash_profile уже есть запуск графической сессии.")
        if not shutil.which("labwc") or not BIN.is_file():
            sys.exit("Сначала установи Labwc и выполни veyra update.")
        new=old+(GLASS_LOGIN if mode == "glass" else LOGIN)
    if mode == "glass":
        prepare_glass()
    sp.run(["bash","--noprofile","--norc","-n"],input=new,check=True)
    with tempfile.NamedTemporaryFile(dir=profile.parent,delete=False) as t:
        t.write(new)
    tmp=Path(t.name)
    try:
        if profile.is_symlink() or profile.read_bytes()!=old:
            sys.exit("Профиль изменился. Попробуй ещё раз.")
        if not undo:
            backup=profile.with_name(".bash_profile.before-veyra")
            if not backup.exists() and not backup.is_symlink():
                with open(backup,"xb",opener=lambda p,f: os.open(p,f,0o600)) as b:
                    b.write(old)
        shutil.copymode(profile,tmp)
        os.replace(tmp,profile)
    finally:
        tmp.unlink(missing_ok=True)
    if undo:
        print("Автозапуск отключён.")
    elif mode == "glass":
        print("После входа на tty1 запустится Veyra с размытием. Откат: veyra rollback")
    else:
        print("После входа на tty1 запустится Labwc. Включить стекло: veyra glass")

def glass_preview():
    if os.geteuid() == 0 or os.getenv("WAYLAND_DISPLAY") or os.getenv("DISPLAY") or os.getenv("SSH_CONNECTION"):
        sys.exit("Запусти veyra glass-preview из локальной текстовой консоли.")
    for command in ("start-hyprland", "foot", "swaybg"):
        if not shutil.which(command):
            sys.exit(f"Не найдена команда {command}. Установи hyprland, foot и swaybg.")
    if not os.access(BIN, os.X_OK):
        sys.exit("Сначала выполни veyra update в Labwc.")
    env = dict(os.environ, VEYRA_PREVIEW_ROOT=str(ROOT), VEYRA_GLASS_PREVIEW="1")
    config = str(ROOT / "preview/hyprland.lua")
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "veyra"
    state.mkdir(parents=True, exist_ok=True)
    log = state / "hyprland.log"
    with log.open("w") as output:
        check = sp.run(["Hyprland", "--verify-config", "--config", config],
                       env=env, cwd=ROOT, stdout=output, stderr=sp.STDOUT)
        if check.returncode:
            sys.exit(f"Проверка настроек Hyprland не прошла. Журнал: {log}")
        with sp.Popen(["start-hyprland", "--", "--config", config], env=env, cwd=ROOT,
                      stdout=sp.PIPE, stderr=sp.STDOUT, text=True, errors="replace") as process:
            for line in process.stdout:
                output.write(line)
                output.flush()
            if process.wait():
                sys.exit(f"Hyprland завершился с ошибкой. Журнал: {log}")


def doctor(as_json=False):
    """Probe the current session without changing device settings or printing private output."""
    import json
    results = []

    def record(name, state, hint="", required=False):
        results.append(dict(name=name, state=state, hint=hint, required=required))

    def probe(name, args, hint, *, required=False, accept=None):
        if not shutil.which(args[0]):
            record(name, "missing", hint, required)
            return
        try:
            proc = sp.run(args, timeout=4, stdin=sp.DEVNULL, stdout=sp.PIPE,
                          stderr=sp.DEVNULL, env=dict(os.environ, LC_ALL="C"))
        except sp.TimeoutExpired:
            record(name, "timeout", hint, required)
            return
        except OSError:
            record(name, "unavailable", hint, required)
            return
        ok = proc.returncode == 0 and (accept is None or accept(proc.stdout.strip()))
        record(name, "ok" if ok else "unavailable", "" if ok else hint, required)

    wayland = bool(os.getenv("WAYLAND_DISPLAY"))
    record("Wayland", "ok" if wayland else "unavailable",
           "" if wayland else "Запусти проверку в терминале графического сеанса", True)
    if wayland:
        probe("Qt / QML", [str(BIN), "--check-ui"], "Проверь сборку и доступ к Wayland", required=True)
    probe("login1", ["busctl", "--system", "call", "org.freedesktop.login1",
          "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "CanPowerOff"],
          "Проверь systemd-logind и права сеанса", required=True,
          accept=lambda out: out in (b's "yes"', b's "challenge"'))
    probe("Динамики", ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], "Проверь WirePlumber и выход звука")
    probe("Микрофон", ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"], "Проверь вход звука")
    probe("Устройства звука", ["pactl", "info"], "Проверь libpulse и звуковой сервер")
    probe("Яркость", ["brightnessctl", "-c", "backlight", "get"], "Проверь подсветку встроенного экрана")
    probe("Wi-Fi", ["nmcli", "radio", "wifi"], "Проверь NetworkManager",
          accept=lambda out: out in (b"enabled", b"disabled"))
    probe("Bluetooth", ["bluetoothctl", "show"], "Проверь BlueZ и адаптер",
          accept=lambda out: b"Powered:" in out)
    probe("Профиль питания", ["powerprofilesctl", "get"], "Проверь power-profiles-daemon")
    probe("Уведомления", ["busctl", "--user", "call", "org.freedesktop.DBus",
          "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", "s", "org.freedesktop.Notifications"],
          "Проверь службу уведомлений в текущем сеансе", accept=lambda out: out == b"b true")
    if not shutil.which("makoctl"):
        record("makoctl", "missing", "Для истории уведомлений нужен mako")
    if as_json:
        print(json.dumps(results, ensure_ascii=False))
    else:
        labels = {"ok": "OK", "missing": "Нет программы", "timeout": "Нет ответа",
                  "unavailable": "Недоступно"}
        for row in results:
            note = " — " + row["hint"] if row["hint"] else ""
            print(f'[{labels[row["state"]]}] {row["name"]}{note}')
    return int(any(row["required"] and row["state"] != "ok" for row in results))


def main():
    if sys.argv[1:] in (["doctor"], ["doctor", "--json"]):
        sys.exit(doctor("--json" in sys.argv))
    if sys.argv[1:2] == ["rdp"]:
        if len(sys.argv) != 3 or sys.argv[2] not in ("enable", "disable", "status", "restart"):
            sys.exit("veyra rdp enable | disable | status | restart")
        sys.exit(sp.call([sys.executable, "-I", ROOT / "remote/rdp.py", sys.argv[2]]))
    if sys.argv[1:2] == ["signin"]:
        args = sys.argv[2:]
        if args not in ([], ["--undo"], ["--check"], ["--update"]):
            sys.exit("veyra signin [--check | --update | --undo]")
        if not args or args == ["--check"]:
            if ROOT != Path.home() / "VeyraOS" or not os.access(BIN, os.X_OK):
                sys.exit("Нужна рабочая сборка ~/VeyraOS/build/veyra.")
            if not shutil.which("start-hyprland"):
                sys.exit("Нет start-hyprland.")
            if sp.call(["Hyprland", "--verify-config", "--config", str(ROOT / "preview/hyprland.lua")],
                       env=dict(os.environ, VEYRA_PREVIEW_ROOT=str(ROOT)), cwd=ROOT):
                sys.exit("Проверь preview/hyprland.lua.")
        sys.exit(sp.call(["sudo", "/usr/bin/python3", "-I", str(ROOT / "login/install.py"), *args], cwd=ROOT))
    if sys.argv[1:2] == ["boot"]:
        args = sys.argv[2:]
        if args == ["--preview"]:
            sys.exit(sp.call(["bash", "boot/frost/preview.sh"], cwd=ROOT))
        if args not in ([], ["--check"], ["--undo"], ["--quiet"]):
            sys.exit("veyra boot [--check | --preview | --quiet | --undo]")
        sys.exit(sp.call(["sudo", "/usr/bin/python3", "-I", str(ROOT / "boot/frost/install.py"), *args], cwd=ROOT))
    if sys.argv[1:] == ["login-preview"]:
        if not shutil.which("qs"):
            sys.exit("Для превью нужен Quickshell (qs).")
        if not Path(WALL).is_file():
            sys.exit(f"Не найдены обои {WALL}")
        sys.exit(sp.call(["qs", "-p", str(ROOT / "login/preview.qml")], cwd=ROOT,
                         env=dict(os.environ, VEYRA_LOGIN_WALL=Path(WALL).as_uri())))
    if sys.argv[1:] == ["genie"]:
        try:
            result = sp.run([sys.executable, "preview/genie.py", "install"], cwd=ROOT)
        except OSError as err:
            sys.exit(f"Не удалось запустить установщик Genie: {err}")
        sys.exit(result.returncode)
    if sys.argv[1:] in (["rollback"], ["glass"]):
        try:
            login(mode="classic" if sys.argv[1] == "rollback" else "glass")
            if sys.argv[1] == "glass":
                prepare_genie()
        except (OSError, sp.CalledProcessError) as err:
            sys.exit(f"Ошибка переключения сессии: {err}")
        return
    if sys.argv[1:] == ["glass-preview"]:
        try:
            glass_preview()
        except (OSError, sp.CalledProcessError) as err:
            sys.exit(f"Ошибка запуска Hyprland: {err}")
        return
    if sys.argv[1:] in (["login"],["login","--undo"]):
        login(len(sys.argv)==3)
        return
    if sys.argv[1:] in (["splash"],["splash","--undo"],["iso"]):
        if sys.argv[1] == "splash" and Path("/boot/grub/veyra-frost").exists():
            sys.exit("Сначала выполни veyra boot --undo. Plymouth пересоздаёт меню GRUB.")
        script="iso/build.sh" if sys.argv[1]=="iso" else "boot/install.sh"
        run("sudo","bash",str(ROOT/script),*sys.argv[2:])
        return
    if sys.argv[1:] != ["update"]:
        sys.exit("Использование: veyra doctor [--json] | update | rdp enable/disable/status/restart | boot [--check | --preview | --quiet | --undo] | signin [--check | --update | --undo] | login-preview | splash [--undo] | iso | login [--undo] | glass | rollback | genie | glass-preview")
    if os.geteuid() == 0 or not os.getenv("WAYLAND_DISPLAY"):
        sys.exit("Запусти в терминале Veyra без sudo.")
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
