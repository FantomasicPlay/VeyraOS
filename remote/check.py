"""Run from a checkout: python remote/check.py [user@laptop].

Build only the checked-in shell revision in a temporary directory, never install
it. A local Linux check and an SSH check run exactly the same probe.
"""
import argparse
import inspect
import io
from pathlib import Path
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
FILES = ("CMakeLists.txt Labels.js main.cpp NotificationFeed.hpp PanelPins.hpp "
         "PanelPreferences.hpp SystemStatus.hpp Tasks.hpp TabCycle.hpp DevicePage.qml Glass.qml "
         "Menu.qml Panel.qml QuickSettings.qml StatusIcon.qml Switcher.qml Tile.qml "
         "devices.py diagnostics.py veyra.py test_notifications.cpp test_pins.cpp test_tabs.cpp test_diagnostics.cpp").split()


def check(files, diagnostics=True, preview=False):
    import os
    from pathlib import Path
    import subprocess
    import tempfile

    if not sys.platform.startswith("linux") or os.geteuid() == 0:
        raise SystemExit("Use a regular Linux desktop account.")
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}")
    if not runtime.is_absolute() or not runtime.is_dir() or runtime.stat().st_uid != os.getuid():
        raise SystemExit("Log into the desktop before testing.")
    env = dict(os.environ, XDG_RUNTIME_DIR=str(runtime), ORBITA_POWER_TEST="1",
               QT_QPA_PLATFORM="wayland")
    if not env.get("WAYLAND_DISPLAY"):
        displays = [p for p in runtime.glob("wayland-*") if p.is_socket() and p.stat().st_uid == os.getuid()]
        if len(displays) != 1:
            raise SystemExit("No unique Wayland session. Run locally in the intended desktop.")
        env["WAYLAND_DISPLAY"] = displays[0].name
    if not env.get("DBUS_SESSION_BUS_ADDRESS") and (runtime/"bus").is_socket():
        env["DBUS_SESSION_BUS_ADDRESS"] = "unix:path=" + str(runtime/"bus")

    with tempfile.TemporaryDirectory(prefix="orbita-check-", dir=Path.home()) as tmp:
        for name, content in files.items():
            if not name or Path(name).name != name or name in (".", ".."):
                raise SystemExit("Invalid source name")
            (Path(tmp)/name).write_bytes(content)
        env["XDG_CONFIG_HOME"] = str(Path(tmp)/"config")
        env["XDG_CACHE_HOME"] = str(Path(tmp)/"cache")
        commands = [
            ["cmake", "-S", ".", "-B", "build", "-G", "Ninja",
             "-DCMAKE_BUILD_TYPE=Release", "-DORBITA_TESTS=ON"],
            ["cmake", "--build", "build", "-j2"],
            ["ctest", "--test-dir", "build", "--output-on-failure"],
            [sys.executable, "-I", "-B", "veyra.py", "doctor"] if diagnostics
            else ["./build/veyra", "--check-ui"],
        ]
        if preview or not diagnostics:
            cmd = ["./build/veyra", "--preview-quick"]
            if not diagnostics:
                cmd.append("--smoke-quick")
            commands.append(cmd)
        for cmd in commands:
            if "--preview-quick" in cmd:
                print("Opening Quick Settings. Close with Esc or the X button.", flush=True)
            try:
                subprocess.run(cmd, check=True, cwd=tmp, env=env, stdin=subprocess.DEVNULL,
                               timeout=900 if "--build" in cmd or "--preview-quick" in cmd else 90)
            except (OSError, subprocess.SubprocessError) as err:
                raise SystemExit(f"Check failed: {err}")
    print("Orbita check passed. No installation performed.")


def snapshot():
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT)
    sha = git("rev-parse", "--verify", "HEAD").decode().strip()
    archive = git("archive", "--format=zip", sha, "--", *FILES)
    with zipfile.ZipFile(io.BytesIO(archive)) as source:
        return sha, {name: source.read(name) for name in FILES}


def payload(files, diagnostics=True, preview=False):
    script = ("import sys\n" + inspect.getsource(check)
              + f"\ncheck({files!r}, diagnostics={diagnostics!r}, preview={preview!r})\n")
    return script.encode("utf-8")


def run(host, preview=False):
    sha, files = snapshot()
    print("Testing committed revision", sha, flush=True)
    if not host:
        check(files, preview=preview)
        return 0
    if host.startswith("-") or any(c.isspace() for c in host):
        raise SystemExit("Expected an SSH alias or user@host.")
    command = ["ssh", "-T", "-o", "ConnectTimeout=8", "-o", "ClearAllForwardings=yes",
               "-o", "StrictHostKeyChecking=yes", host, "python3 -I -X utf8 -"]
    result = subprocess.run(command, input=payload(files, preview=preview))
    if result.returncode == 255:
        print("SSH connection failed. Check your existing SSH connection and host key.", file=sys.stderr)
    return result.returncode


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", nargs="?", help="SSH alias or user@host. Omit for local Linux.")
    parser.add_argument("--preview", action="store_true", help="Open temporary Quick Settings after checks")
    args = parser.parse_args()
    try:
        sys.exit(run(args.host, args.preview))
    except (OSError, subprocess.CalledProcessError, KeyError) as error:
        sys.exit(str(error))
