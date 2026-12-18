#!/usr/bin/env python3
"""Veyra window decorations for Labwc. Run as your desktop user."""
from pathlib import Path
import os, sys, subprocess, shutil, tempfile
import xml.etree.ElementTree as ET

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
window.active.border.color: #466288
window.inactive.border.color: #273549
window.active.title.bg: Solid
window.inactive.title.bg: Solid
window.active.title.bg.color: #14243af5
window.inactive.title.bg.color: #101a2bf5
window.active.label.text.color: #f3f7ff
window.inactive.label.text.color: #a4b4cb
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
    put("theme/cornerRadius","6")
    put("theme/titlebar/layout",":iconify,max,close")
    put("theme/titlebar/showTitle","yes")
    ET.indent(root)
    result=ET.tostring(root, encoding="utf-8",xml_declaration=True)
    ET.fromstring(result)
    theme.mkdir(parents=True,exist_ok=True)
    write(theme/"themerc",style.encode())
    for name,(color,path) in icons.items():
        for state in ("active","inactive"):
            for hover in ("","_hover"):
                opacity="1" if hover or state=="active" else "0.55"
                glyph=f'<path d="{path}" stroke="#111a2a" fill="none" stroke-width="1.6" stroke-linecap="round"/>' if hover else ""
                svg=f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><circle cx="12" cy="12" r="7" fill="{color}" opacity="{opacity}"/>{glyph}</svg>'
                write(theme/f"{name}{hover}-{state}.svg",svg.encode())
    if not saved.exists() and rc.exists():
        write(backup,raw)
    write(saved,result)
    write(rc,result)

def undo():
    if not saved.exists() or not rc.exists() or rc.read_bytes()!=saved.read_bytes():
        sys.exit("No matching installation or rc.xml has changed. Check backup first.")
    if backup.exists():
        os.replace(backup,rc)
    else:
        rc.unlink()
    saved.unlink()

if __name__=="__main__":
    if hasattr(os,"geteuid") and os.geteuid()==0:
        sys.exit("Run without sudo.")
    if sys.argv[1:] not in ([],["--undo"]):
        sys.exit("Usage: python veyra-theme.py [--undo]")
    config.mkdir(parents=True,exist_ok=True)
    if rc.is_symlink():
        sys.exit("rc.xml is a symbolic link. No changes made.")
    if len(sys.argv)>1:
        undo()
    else:
        install()
    if shutil.which("labwc") and os.getenv("WAYLAND_DISPLAY"):
        subprocess.run(["labwc","-r"],check=True)
    else:
        print("Run labwc -r inside Labwc.")
    print("OK")
