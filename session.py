#!/usr/bin/env python3
"""Labwc integration, run in the user's session."""
from pathlib import Path
import os, shlex, shutil, subprocess as sp, sys, tempfile
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parent
CONFIG=Path(os.environ.get("XDG_CONFIG_HOME") or Path.home()/".config")/"labwc"
AUTO=CONFIG/"autostart"
BEFORE=CONFIG/"autostart.before-veyra"
STAMP=CONFIG/"autostart.veyra-applied"
MAKO=CONFIG/"veyra-mako.conf"
STYLE="""font=Sans 11
background-color=#221a33f5
text-color=#ecf3ff
border-color=#a98bc4bf
border-radius=11
border-size=1
width=340
padding=16
margin=12
anchor=top-right
default-timeout=5000
max-visible=4
[urgency=critical]
border-color=#ff8383
default-timeout=0
"""
def keys(root,ns):
    kb=root.find(ns+"keyboard")
    if kb is None:
        kb=ET.SubElement(root,ns+"keyboard")
    if kb.find(ns+"default") is None and kb.find(ns+"keybind") is None:
        ET.SubElement(kb,ns+"default")
    binds={"XF86AudioRaiseVolume":"wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+",
           "XF86AudioLowerVolume":"wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",
           "XF86AudioMute":"wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle",
           "XF86AudioMicMute":"wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle",
           "W-Return":"foot"}
    script="python3 "+shlex.quote(str(ROOT/"session.py"))+" "
    for key,arg in (("XF86MonBrightnessUp","up"),("XF86MonBrightnessDown","down"),
                    ("Print","screen"),("S-Print","area"),("W-S-Print","area")):
        binds[key]=script+arg
    for key,cmd in binds.items():
        existing=kb.find(ns+"keybind[@key='"+key+"']")
        if existing is not None:
            continue
        node=ET.SubElement(kb,ns+"keybind",key=key)
        ET.SubElement(node,ns+"action",name="Execute",command=cmd)

def configure(write,undo=False):
    if undo:
        if STAMP.exists() and AUTO.exists() and STAMP.read_bytes()==AUTO.read_bytes():
            if BEFORE.exists(): os.replace(BEFORE,AUTO)
            else: AUTO.unlink()
            STAMP.unlink()
        return
    if AUTO.is_symlink() or (STAMP.exists() and (not AUTO.exists() or AUTO.read_bytes()!=STAMP.read_bytes())):
        print("Keeping customized Labwc autostart")
        return
    if not STAMP.exists() and BEFORE.exists():
        print("Existing backup found, keeping autostart")
        return
    if AUTO.exists() and not STAMP.exists(): shutil.copy2(AUTO,BEFORE)
    old=BEFORE.read_text() if BEFORE.exists() else ""
    lines=[line for line in old.splitlines() if line.strip() not in ("foot &","foot&")]
    cmd="python3 "+shlex.quote(str(ROOT/"session.py"))+" start &"
    if not any("build/veyra" in line and not line.lstrip().startswith("#") for line in lines):
        lines.append(cmd)
    if not any("lxqt-policykit-agent" in line for line in lines):
        lines.append("lxqt-policykit-agent &")
    content=("\n".join(lines)+"\n").encode()
    write(MAKO,STYLE.encode())
    write(AUTO,content)
    AUTO.chmod(0o700)
    write(STAMP,content)

def notifications():
    if shutil.which("mako") and sp.run(["pgrep","-u",str(os.getuid()),"-x","mako"],
                                      stdout=sp.DEVNULL).returncode:
        sp.Popen(["mako","-c",str(MAKO)],start_new_session=True,
                 stdin=sp.DEVNULL,stdout=sp.DEVNULL,stderr=sp.DEVNULL)

def main(action):
    if action=="start":
        import veyra
        notifications()
        if os.getenv("HYPRLAND_INSTANCE_SIGNATURE") and (Path.home()/".local/state/veyra/rdp/enabled").exists():
            sp.Popen([sys.executable, "-I", ROOT/"remote/rdp.py", "_login"])
        if not any(veyra.owned(int(p.name)) for p in Path("/proc").iterdir() if p.name.isdecimal()):
            try: veyra.start()
            except (OSError,SystemExit): sp.Popen(["foot"])
    elif action in ("up","down"):
        cmd=["brightnessctl","-c","backlight"]
        val=int(sp.check_output(cmd+["-m","info"],text=True).split(",")[3].rstrip("%"))
        val=max(5,min(100,val+(5 if action=="up" else -5)))
        sp.run(cmd+["set",str(val)+"%"],check=True)
    elif action in ("screen","area"):
        cmd=["grim"]
        if action=="area":
            region=sp.run(["slurp"],capture_output=True,text=True)
            if region.returncode or not region.stdout.strip(): return
            cmd+=["-g",region.stdout.strip()]
        with tempfile.TemporaryFile() as png:
            sp.run(cmd+["-"],stdout=png,check=True)
            png.seek(0)
            sp.run(["wl-copy","--type","image/png"],stdin=png,check=True)
        if shutil.which("notify-send"):
            sp.run(["notify-send","Veyra","Снимок в буфере обмена"])

if __name__=="__main__":
    main(sys.argv[1])
