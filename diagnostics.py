"""Read-only checks shared by the shell and the command line."""
from concurrent.futures import ThreadPoolExecutor
import os
import shutil
import subprocess as sp


def doctor(as_json=False, binary=None):
    """Probe the current session without changing device settings or printing private output."""
    import json
    results = []
    jobs = []

    def record(name, state, hint="", required=False):
        results.append(dict(name=name, state=state, hint=hint, required=required))

    def probe(name, args, hint, *, required=False, accept=None):
        jobs.append((name, args, hint, required, accept))

    def execute(job):
        name, args, hint, required, accept = job
        if not shutil.which(args[0]):
            return name, "missing", hint, required
        try:
            proc = sp.run(args, timeout=4, stdin=sp.DEVNULL, stdout=sp.PIPE,
                          stderr=sp.DEVNULL, env=dict(os.environ, LC_ALL="C"))
        except sp.TimeoutExpired:
            return name, "timeout", hint, required
        except OSError:
            return name, "unavailable", hint, required
        ok = proc.returncode == 0 and (accept is None or accept(proc.stdout.strip()))
        return name, "ok" if ok else "unavailable", "" if ok else hint, required

    wayland = bool(os.getenv("WAYLAND_DISPLAY"))
    record("Wayland", "ok" if wayland else "unavailable",
           "" if wayland else "Запусти проверку в терминале графического сеанса", True)
    if wayland and binary is not None:
        probe("Qt / QML", [str(binary), "--check-ui"], "Проверь сборку и доступ к Wayland", required=True)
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
    with ThreadPoolExecutor(max_workers=4) as pool:
        for result in pool.map(execute, jobs):
            record(*result)
    if shutil.which("makoctl"):
        record("makoctl", "ok")
    else:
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


if __name__ == "__main__":
    # The running shell already loaded Qt. Always return the individual check
    # results, even if a required service failed.
    doctor(as_json=True)
