#!/usr/bin/env python3
"""Veyra window decorations for Labwc. Run as your desktop user."""
from pathlib import Path
import os, sys, subprocess, shutil, tempfile
import xml.etree.ElementTree as ET
import session

home = Path.home()
config = Path(os.getenv("XDG_CONFIG_HOME") or home/".config")/"labwc"
data = Path(os.getenv("XDG_DATA_HOME") or home/".local/share")
rc = config/"rc.xml"
backup = config/"rc.xml.before-veyra"
saved = config/"rc.xml.veyra-applied"
theme = data/"themes/Veyra-Orbit/labwc"
style = """border.width: 1
window.titlebar.padding.width: 8
window.titlebar.padding.height: 4
window.active.border.color: #76618e
window.inactive.border.color: #42394c
window.active.title.bg: Solid
window.inactive.title.bg: Solid
window.active.title.bg.color: #281f39f5
window.inactive.title.bg.color: #1c1725f5
window.active.label.text.color: #f3f7ff
window.inactive.label.text.color: #b7abc4
window.label.text.justify: Center
window.button.width: 24
window.button.height: 24
window.button.spacing: 0
"""
icons = {
    "iconify": ("#ffca44","M8 12H16"),
    "max": ("#41d76a","M8.5 8.5H15.5V15.5H8.5Z"),
    "max_toggled": ("#41d76a","M8 10H14V16H8Z M10 8H16V14"),
    "close": ("#ff6069","M9 9L15 15M15 9L9 15")
}

def write(path, content):
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
        f.write(content)
    os.replace(f.name,path)

qt_dir = config.parent / "qt6ct"
qt_conf = qt_dir / "qt6ct.conf"
palette = qt_dir / "colors/Veyra-Orbit.conf"
qt_marker = config / "veyra-qt6ct.saved"


def qt_files(legacy=False):
    # QPalette roles from WindowText through Accent.
    colors = ("ecf3ff 20314b 456080 344c69 0a1220 293e58 ecf3ff ffffff "
              "ecf3ff 101b2c 17243a 060c17 245e91 ffffff 69ccff b49aff "
              "142137 000000 223551 f4f8ff 93a8c3 65caff").split()
    if not legacy:
        colors = ("eee8f5 322742 6d5b81 534465 130f1b 3f334f eee8f5 ffffff "
                  "eee8f5 1b1624 241c31 0d0a12 644586 ffffff c7a3ff b49aff "
                  "211a2d 000000 3b2e4d f4eefb a99ab8 c3a2eb").split()
    rows = ["[ColorScheme]"]
    for state in ("active", "inactive", "disabled"):
        values = colors.copy()
        if state != "active":
            values[12] = "324865" if legacy else "4c3b60"
        if state == "disabled":
            for i in (0, 6, 8, 13, 14, 15, 20):
                values[i] = "8294ac" if legacy else "93869e"
        rows.append(state + "_colors=" + ", ".join("#ff" + c for c in values))
    appearance = ("[Appearance]\nstyle=Fusion\nicon_theme=Papirus-Dark\n"
                  f"custom_palette=true\ncolor_scheme_path={palette}\n")
    return appearance.encode(), ("\n".join(rows) + "\n").encode()


def configure_qt(restore=False):
    conf, scheme = qt_files()
    _, legacy_scheme = qt_files(legacy=True)
    owns_palette = (
        all(p.is_file() and not p.is_symlink() for p in (qt_marker, qt_conf, palette))
        and qt_marker.read_bytes() == conf
        and qt_conf.read_bytes() == conf
    )
    if restore:
        if qt_marker.is_file() and qt_marker.read_bytes() == conf:
            if qt_conf.is_file() and qt_conf.read_bytes() == conf:
                qt_conf.unlink()
                if palette.is_file() and palette.read_bytes() in (scheme, legacy_scheme):
                    palette.unlink()
            qt_marker.unlink()
        return
    if not shutil.which("qt6ct"):
        print("Orbit: install qt6ct for dark Qt applications.")
        return
    if owns_palette and palette.read_bytes() == legacy_scheme:
        write(palette, scheme)
        return
    if any(p.exists() or p.is_symlink() for p in (qt_conf, palette)):
        if not qt_marker.exists():
            print("Orbit: keeping existing qt6ct settings.")
        return
    palette.parent.mkdir(parents=True, exist_ok=True)
    write(palette, scheme)
    write(qt_conf, conf)
    write(qt_marker, conf)


def install():
    if saved.exists() and (not rc.exists() or rc.read_bytes()!=saved.read_bytes()):
        sys.exit("rc.xml changed since install. No changes made.")
    if not saved.exists() and backup.exists():
        sys.exit("Existing backup found. No changes made.")
    src = rc if rc.exists() else Path("/etc/xdg/labwc/rc.xml")
    raw = src.read_bytes() if src.exists() else b"<labwc_config/>"
    root = ET.fromstring(raw,parser=ET.XMLParser(target=ET.TreeBuilder(insert_comments=True)))
    ns = root.tag.split("}")[0]+"}" if "}" in root.tag else ""
    if ns:
        ET.register_namespace("",ns[1:-1])
    if root.tag not in (ns+"labwc_config",ns+"openbox_config"):
        sys.exit("Unexpected rc.xml root")
    def put(path,value):
        node=root
        for key in path.split("/"):
            if key in node.attrib:
                node.set(key,value)
                return
            child=node.find(ns+key)
            node=child if child is not None else ET.SubElement(node,ns+key)
        node.text=value
    put("theme/name","Veyra-Orbit")
    put("theme/cornerRadius","11")
    put("theme/titlebar/layout",":iconify,max,close")
    put("theme/titlebar/showTitle","yes")
    session.keys(root,ns)
    ET.indent(root)
    result=ET.tostring(root, encoding="utf-8",xml_declaration=True)
    ET.fromstring(result)
    theme.mkdir(parents=True,exist_ok=True)
    write(theme/"themerc",style.encode())
    for name,(color,path) in icons.items():
        for state in ("active","inactive"):
            for hover in ("","_hover"):
                opacity="1" if hover or state=="active" else "0.55"
                glyph=f'<path d="{path}" stroke="#1c1725" fill="none" stroke-width="1.6" stroke-linecap="round"/>' if hover else ""
                svg=f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><circle cx="12" cy="12" r="7" fill="{color}" opacity="{opacity}"/>{glyph}</svg>'
                write(theme/f"{name}{hover}-{state}.svg",svg.encode())
    if not saved.exists() and rc.exists():
        write(backup,raw)
    write(saved,result)
    write(rc,result)
    configure_qt()
    session.configure(write)
    if os.getenv("WAYLAND_DISPLAY"): session.notifications()

def undo():
    if not saved.exists() or not rc.exists() or rc.read_bytes()!=saved.read_bytes():
        sys.exit("No matching installation or rc.xml has changed. Check backup first.")
    if backup.exists():
        os.replace(backup,rc)
    else:
        rc.unlink()
    saved.unlink()
    configure_qt(restore=True)
    session.configure(write,undo=True)

if __name__=="__main__":
    if hasattr(os,"geteuid") and os.geteuid()==0:
        sys.exit("Run without sudo.")
    if sys.argv[1:] not in ([],["--undo"],["--update"]):
        sys.exit("Usage: python veyra-theme.py [--undo]")
    config.mkdir(parents=True,exist_ok=True)
    if rc.is_symlink():
        sys.exit("rc.xml is a symbolic link. No changes made.")
    if sys.argv[1:] == ["--undo"]:
        undo()
    else:
        install()
    if os.getenv("VEYRA_GLASS_PREVIEW"):
        print("Сессия Hyprland активна.")
    elif shutil.which("labwc") and os.getenv("WAYLAND_DISPLAY"):
        subprocess.run(["labwc","-r"],check=True)
    else:
        print("Run labwc -r inside Labwc.")
    # The 0.5 updater invokes this freshly pulled file without arguments.
    updating = sys.argv[1:] == ["--update"]
    if not sys.argv[1:] and os.getenv("WAYLAND_DISPLAY"):
        try:
            parent = Path(f"/proc/{os.getppid()}/cmdline").read_bytes().rstrip(b"\0").split(b"\0")
            updating = len(parent) >= 2 and parent[-1] == b"update" and Path(os.fsdecode(parent[-2])).name == "veyra.py"
        except OSError:
            updating = False
    if updating:
        import veyra
        veyra.migrate_glass()
    print("OK")
