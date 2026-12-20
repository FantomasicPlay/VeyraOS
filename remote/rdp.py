"""Opt-in desktop sharing for an existing Veyra Hyprland login."""
import os
from pathlib import Path
import shutil
import socket
import subprocess as sp
import sys
import time

UNIT = "veyra-rdp.service"
DATA = Path.home() / ".local/state/veyra/rdp"
FLAG = DATA / "enabled"
CTL = ["systemctl", "--user"]


def ready(host, port):
    try:
        with socket.create_connection((host, port), timeout=0.4) as conn:
            return conn.makefile("rb").read(4) == b"RFB " if port == 5900 else True
    except OSError:
        return False


def prepare():
    DATA.mkdir(mode=0o700, parents=True, exist_ok=True)
    DATA.chmod(0o700)
    key, cert = DATA / "key.pem", DATA / "cert.pem"
    if not (key.is_file() and cert.is_file()) or sp.call(
            ["openssl", "x509", "-in", cert, "-noout", "-checkend", "86400"],
            stdout=sp.DEVNULL):
        sp.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
                "-days", "365", "-subj", "/CN=Veyra-RDP", "-addext",
                "subjectAltName=IP:127.0.0.1", "-keyout", key, "-out", cert],
               check=True, stderr=sp.PIPE)
    key.chmod(0o600)
    config = DATA / "xrdp.ini"
    config.write_text(f"""[Globals]
ini_version=1
port=tcp://127.0.0.1:3389
security_layer=tls
certificate={cert}
key_file={key}
ssl_protocols=TLSv1.2, TLSv1.3
autorun=Veyra
max_bpp=32
allow_channels=true
bitmap_compression=true
bulk_compression=true

[Logging]
LogFile={DATA}/xrdp.log
LogLevel=WARNING
EnableConsole=true
ConsoleLevel=INFO

[Channels]
drdynvc=true
cliprdr=true
rdpsnd=false
rdpdr=false

[Veyra]
name=Veyra OS
lib=libvnc.so
ip=127.0.0.1
port=5900
username=na
password=na
""")
    return config


def display():
    return Path(os.environ["XDG_RUNTIME_DIR"]) / os.environ["WAYLAND_DISPLAY"]


def free_ports():
    for host, port in (("127.0.0.1", 3389), ("127.0.0.1", 5900), ("::1", 5900)):
        with socket.socket(socket.AF_INET6 if ":" in host else socket.AF_INET) as sock:
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:
                sock.bind((host, port))
            except OSError as err:
                raise RuntimeError(f"{host} порт {port}: {err}. Останови ручной запуск XRDP и WayVNC.") from err


def serve():
    if not FLAG.exists() or not display().is_socket():
        return
    free_ports()
    config = prepare()
    children = []
    try:
        children.append(sp.Popen(["wayvnc", "127.0.0.1:5900", "[::1]:5900"]))
        for _ in range(50):
            if children[0].poll() is not None:
                raise RuntimeError("WayVNC завершился при запуске")
            if ready("127.0.0.1", 5900) and ready("::1", 5900):
                break
            time.sleep(0.1)
        else:
            raise RuntimeError("WayVNC не отвечает на IPv4 и IPv6")
        children.append(sp.Popen(["xrdp", "--nodaemon", "--config", config]))
        while FLAG.exists() and display().is_socket():
            if any(child.poll() is not None for child in children):
                raise RuntimeError("WayVNC или XRDP остановился")
            time.sleep(1)
    finally:
        for child in reversed(children):
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=2)
                except sp.TimeoutExpired:
                    child.kill()
                    child.wait()


def active():
    return sp.call([*CTL, "is-active", "--quiet", UNIT]) == 0


def wait_ready():
    for _ in range(80):
        if active() and ready("127.0.0.1", 3389):
            print("Veyra RDP запущен. Подключайся через SSH.")
            return
        time.sleep(0.15)
    raise RuntimeError("Проверь journalctl --user -u veyra-rdp -n 40 --no-pager")


def main(action):
    if os.geteuid() == 0:
        raise RuntimeError("Запусти без sudo")
    os.umask(0o077)
    if action == "_serve":
        return serve()
    if action == "status":
        print("Автозапуск:", "включён" if FLAG.exists() else "выключен")
        print("Служба:", "работает" if active() else "остановлена")
        for host, port in (("127.0.0.1", 5900), ("::1", 5900), ("127.0.0.1", 3389)):
            print(host, port, "доступен" if ready(host, port) else "нет ответа")
        return
    if action == "disable":
        FLAG.unlink(missing_ok=True)
        if active():
            sp.run([*CTL, "stop", UNIT], check=True)
        print("Автозапуск отключён")
        return
    if action == "restart":
        if not FLAG.exists():
            raise RuntimeError("Сначала выполни veyra rdp enable")
        if active():
            sp.run([*CTL, "restart", UNIT], check=True)
            return wait_ready()
    elif action not in ("enable", "_login"):
        raise RuntimeError("veyra rdp enable | disable | status | restart")
    if action == "_login" and not FLAG.exists():
        return
    if active():
        print("Служба уже работает")
        return
    if not os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or not os.getenv("WAYLAND_DISPLAY") or not display().is_socket():
        raise RuntimeError("Запусти в терминале Hyprland на ноутбуке")
    for name in ("wayvnc", "xrdp", "openssl", "systemd-run"):
        if not shutil.which(name):
            raise RuntimeError("Не найден " + name)
    free_ports()
    DATA.mkdir(mode=0o700, parents=True, exist_ok=True)
    new = not FLAG.exists()
    FLAG.touch()
    try:
        sp.run(["systemd-run", "--user", "--collect", "--unit=" + UNIT,
                "--property=Restart=on-failure", "--property=RestartSec=4",
                "--property=StartLimitIntervalSec=60", "--property=StartLimitBurst=5",
                "--property=NoNewPrivileges=yes", "--property=UMask=0077",
                "--setenv=WAYLAND_DISPLAY=" + os.environ["WAYLAND_DISPLAY"],
                "--setenv=HYPRLAND_INSTANCE_SIGNATURE=" + os.environ["HYPRLAND_INSTANCE_SIGNATURE"],
                sys.executable, "-I", str(Path(__file__).resolve()), "_serve"], check=True)
        wait_ready()
    except BaseException:
        if new:
            FLAG.unlink(missing_ok=True)
            sp.call([*CTL, "stop", UNIT])
        raise


if __name__ == "__main__":
    try:
        main(sys.argv[1] if len(sys.argv) == 2 else "")
    except (OSError, RuntimeError, sp.SubprocessError) as err:
        sys.exit(str(err))
