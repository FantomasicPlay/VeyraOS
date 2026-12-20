"""Opt-in SDDM setup. Never start or stop a running graphical session."""
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import shutil
import subprocess as sp
import sys

ROOT = Path(__file__).resolve().parents[1]
THEME = Path("/usr/share/sddm/themes/veyra-frost")
SESSION = Path("/usr/share/wayland-sessions/veyra.desktop")
LAUNCH = Path("/usr/local/bin/veyra-session")
CONF = Path("/etc/sddm.conf.d/90-veyra-frost.conf")
DM = Path("/etc/systemd/system/display-manager.service")
STATE = Path("/var/lib/veyra/signin.json")
NAMES = ("Main.qml", "LoginView.qml", "metadata.desktop")


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def checksum(data):
    return hashlib.sha256(data).hexdigest()


def payload(user):
    files = {THEME / n: (ROOT / "login" / n).read_bytes() for n in NAMES}
    files[THEME / "theme.conf"] = f"[General]\nDefaultUser={user}\n".encode()
    files[THEME / "Earth-Starlink.png"] = (ROOT / "Earth-Starlink.png").read_bytes()
    files[THEME / "veyra.svg"] = (ROOT / "boot/veyra.svg").read_bytes()
    files[SESSION] = (ROOT / "login/veyra.desktop").read_bytes()
    files[LAUNCH] = (ROOT / "login/veyra-session").read_bytes()
    files[CONF] = b"[General]\nDisplayServer=x11\n[Theme]\nCurrent=veyra-frost\n"
    return files


def target():
    return sp.check_output(["systemctl", "get-default"], text=True).strip()


def undo():
    record = json.loads(STATE.read_text())
    paths = [Path(p) for p in record["files"]]
    for path in paths:
        check(not path.is_symlink() and checksum(path.read_bytes()) == record["files"][str(path)],
              f"Файл изменён вручную: {path}")
    check(not os.path.lexists(DM) or DM.resolve().name == "sddm.service",
          "Уже выбран другой менеджер входа.")
    if record["target"] == "multi-user.target" and target() == "graphical.target":
        sp.run(["systemctl", "set-default", "multi-user.target"], check=True)
    sp.run(["systemctl", "disable", "sddm.service"], check=True)
    for path in paths:
        path.unlink()
    STATE.unlink()
    if not any(THEME.iterdir()):
        THEME.rmdir()
    print("После перезагрузки вернётся прежний вход.")


def setup(dry):
    user = os.environ.get("SUDO_USER", "")
    check(re.fullmatch(r"[a-zA-Z_][a-zA-Z0-9_.-]*", user) and user != "root",
          "Запусти veyra signin без sudo.")
    check(Path(pwd.getpwnam(user).pw_dir) / "VeyraOS" == ROOT, "Ожидается ~/VeyraOS.")
    check(not STATE.exists(), "Уже установлено. Для отката — veyra signin --undo")
    check(not os.path.lexists(DM) and sp.run(["systemctl", "is-active", "--quiet", "sddm.service"]).returncode != 0,
          "Уже настроен дисплейный менеджер. Его настройки оставлены без изменений.")
    previous = target()
    check(previous in {"multi-user.target", "graphical.target"}, "Нестандартный режим загрузки.")
    for binary in ("sddm", "Xorg", "start-hyprland"):
        check(shutil.which(binary), "Не найден " + binary)
    check(shutil.which("sddm-greeter-qt6") or shutil.which("sddm-greeter"), "Нет SDDM greeter.")
    for path in [Path("/etc/sddm.conf"), *CONF.parent.glob("*.conf")]:
        if path.is_file():
            check(not re.search(r"(?mi)^\s*(Current|ThemeDir|DisplayServer|SessionDir|User)\s*=\s*\S", path.read_text()),
                  f"Есть пользовательские настройки SDDM в {path}")
    files = payload(user)
    check(not os.path.lexists(THEME), f"Каталог уже существует: {THEME}")
    for path, data in files.items():
        check(data and not os.path.lexists(path), f"Конфликт или пустой ресурс: {path}")
    sp.run(["sh", "-n", ROOT / "login/veyra-session"], check=True)
    if dry:
        print("Проверены файлы темы, SDDM, Xorg, Hyprland и режим запуска.")
        return
    record = {"target": previous, "files": {str(p): checksum(v) for p, v in files.items()}}
    created = []
    enabling = False
    try:
        STATE.parent.mkdir(parents=True, exist_ok=True)
        THEME.mkdir(parents=True)
        for path, data in [*files.items(), (STATE, json.dumps(record).encode())]:
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open("xb") as dest:
                created.append(path)
                dest.write(data)
            path.chmod(0o755 if path == LAUNCH else 0o600 if path == STATE else 0o644)
        enabling = True
        sp.run(["systemctl", "enable", "sddm.service"], check=True)
        check(DM.resolve().name == "sddm.service", "Не создан display-manager.service.")
        if previous != "graphical.target":
            sp.run(["systemctl", "set-default", "graphical.target"], check=True)
    except BaseException:
        if enabling:
            sp.run(["systemctl", "disable", "sddm.service"])
            if previous != "graphical.target":
                sp.run(["systemctl", "set-default", previous])
        for path in reversed(created):
            path.unlink(missing_ok=True)
        if THEME.is_dir() and not any(THEME.iterdir()):
            THEME.rmdir()
        raise
    print("Вход Veyra включён со следующей загрузки. Откат — veyra signin --undo")


if __name__ == "__main__":
    try:
        check(os.geteuid() == 0 and sys.argv[1:] in ([], ["--check"], ["--undo"]), "Используй veyra signin.")
        os.umask(0o022)
        if sys.argv[1:] == ["--undo"]:
            undo()
        else:
            setup("--check" in sys.argv)
    except (ValueError, KeyError, OSError, sp.CalledProcessError) as err:
        sys.exit(f"Veyra Sign-in: {err}")
