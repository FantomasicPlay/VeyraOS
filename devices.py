"""Short-lived device queries for QuickSettings. No shell, no password handling."""
import json
import os
import re
import subprocess
import sys

MAC = r"(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}"
PROFILES = {"power-saver": "Энергосбережение", "balanced": "Баланс",
            "performance": "Производительность"}


def run(*args, timeout=5):
    return subprocess.run(args, check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL,
                          env={**os.environ, "LC_ALL": "C.UTF-8", "NO_COLOR": "1"},
                          encoding="utf-8", errors="replace", timeout=timeout).stdout.strip()


def row(key, label, active=False, detail="", available=True):
    return dict(key=key, label=label, active=active, detail=detail, available=available)


def audio(kind):
    nodes = json.loads(run("pactl", "--format=json", "list", kind + "s"))
    if not nodes:
        return []
    default = run("pactl", "get-default-" + kind)
    return [row(node["name"], node.get("description") or node["name"],
                node["name"] == default, "По умолчанию" if node["name"] == default else "")
            for node in nodes if node.get("name") and not node["name"].endswith(".monitor")
            and not node["name"].startswith("-")]


def saved():
    data = run("nmcli", "-t", "-e", "no", "-f", "UUID,TYPE,DEVICE,NAME", "connection", "show")
    result = []
    for line in data.splitlines():
        fields = line.split(":", 3)
        if len(fields) != 4:
            continue
        uuid, kind, device, name = fields
        if kind in ("802-11-wireless", "wifi") and re.fullmatch(r"[a-fA-F0-9-]{36}", uuid):
            active = device not in ("", "--")
            result.append(row(uuid, name, active, "Подключено" if active else "Сохранённая сеть"))
    return sorted(result, key=lambda r: not r["active"])


def nearby():
    data = run("nmcli", "-t", "-e", "no", "-f", "ACTIVE,SIGNAL,SECURITY,SSID",
               "device", "wifi", "list", "--rescan", "auto", timeout=12)
    unique = {}
    for line in data.splitlines():
        parts = line.split(":", 3)
        if len(parts) != 4 or not parts[3] or not parts[1].isdigit():
            continue
        active, signal, security, name = parts
        score = (active == "yes", int(signal))
        if name not in unique or score > unique[name][0]:
            detail = signal + "%  ·  " + (security if security not in ("", "--") else "Открытая сеть")
            unique[name] = score, row("", name, score[0], detail, False)
    return [r for _, r in sorted(unique.values(), key=lambda item: item[0], reverse=True)]


def bluetooth():
    status = run("bluetoothctl", "show")
    match = re.search(r"Powered:\s*(yes|no)", status)
    if not match:
        raise ValueError("adapter unavailable")
    on = match[1] == "yes"
    items = [row("off" if on else "on", "Bluetooth", on, "Включён" if on else "Выключен")]
    if on:
        connected = set(re.findall(r"^Device (" + MAC + r") ", run("bluetoothctl", "devices", "Connected"), re.M))
        paired = run("bluetoothctl", "devices", "Paired")
        for addr, name in re.findall(r"^Device (" + MAC + r") (.+)$", paired, re.M):
            active = addr in connected
            items.append(row(("disconnect:" if active else "connect:") + addr, name, active,
                             "Отключить" if active else "Подключить"))
    return items


def profiles():
    current = run("powerprofilesctl", "get")
    available = re.findall(r"^\s*\*?\s*([a-z-]+):\s*$", run("powerprofilesctl", "list"), re.M)
    return [row(key, title, key == current, "Активен" if key == current else "")
            for key, title in PROFILES.items() if key in available]


def query(page):
    return {"sink": lambda: audio("sink"), "source": lambda: audio("source"),
            "saved": saved, "nearby": nearby, "bluetooth": bluetooth, "profiles": profiles}[page]()


def apply(page, key):
    # Revalidate against live objects, including the requested direction of BT toggles.
    if not key or not any(r["key"] == key and r["available"] for r in query(page)):
        raise ValueError("stale selection")
    if page in ("sink", "source"):
        run("pactl", "set-default-" + page, key)
    elif page == "profiles":
        run("powerprofilesctl", "set", key)
    elif page == "saved":
        run("nmcli", "-w", "18", "connection", "up", "uuid", key, timeout=20)
    elif page == "bluetooth":
        args = ["power", key] if key in ("on", "off") else key.split(":", 1)
        run("bluetoothctl", "--timeout", "12", *args, timeout=15)
    else:
        raise ValueError("unsupported operation")


def main(page, key=""):
    try:
        if key:
            apply(page, key)
        return {"items": query(page)}
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        return {"error": "change" if key else "query"}


if __name__ == "__main__":
    print(json.dumps(main(*sys.argv[1:])))
