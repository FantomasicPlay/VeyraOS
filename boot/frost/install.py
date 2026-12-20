"""Opt-in Frost menu for stock Arch x86_64 UEFI GRUB. No EFI writes."""
import hashlib
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess as sp
import sys
import tempfile

HERE = Path(__file__).resolve().parent
CFG = Path("/boot/grub/grub.cfg")
STATE = CFG.parent / "veyra-frost"
WIN = Path("EFI/Microsoft/Boot/bootmgfw.efi")


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def output(*args):
    return sp.check_output(args, text=True).strip()


def digest(data):
    return hashlib.sha256(data).hexdigest()


def windows():
    for mount in map(Path, ("/efi", "/boot/efi", "/boot")):
        loader = mount / WIN
        if not loader.is_file() or output("findmnt", "-no", "FSTYPE", "-T", loader) != "vfat":
            continue
        require(Path(output("findmnt", "-no", "TARGET", "-T", loader)) == mount,
                "Проверь точку монтирования EFI.")
        with loader.open("rb") as file:
            require(file.read(2) == b"MZ", "Повреждён заголовок Windows EFI.")
        uuid = output("grub-probe", "-t", "fs_uuid", loader)
        require(re.fullmatch(r"[a-fA-F0-9]{4}-[a-fA-F0-9]{4}", uuid), "Неизвестный UUID EFI.")
        print("Windows EFI:", loader, uuid)
        return uuid
    raise ValueError("Нет Windows Boot Manager на смонтированном ESP (/efi, /boot/efi или /boot).")


def silent_body(body):
    # Only the standard progress echoes directly preceding kernel/initrd.
    body = re.sub(r"(?m)^[ \t]*echo[ \t]+[^\n]*\n(?=[ \t]*(?:linux|initrd)[ \t])", "", body)
    def kernel(m):
        line = m[0]
        require(not line.rstrip().endswith("\\") and " -- " not in line,
                "Нестандартные аргументы ядра.")
        additions = ["quiet", "splash", "loglevel=3", "systemd.show_status=error",
                     "rd.systemd.show_status=error"]
        for item in additions:
            key = item.split("=")[0]
            if not re.search(r"(?<!\S)" + re.escape(key) + r"(?:=|\s|$)", line):
                line += " " + item
        return line
    return re.sub(r"(?m)^[ \t]*linux[ \t]+[^\n]+", kernel, body, count=1)


def quiet_menu(source):
    start = source.index("menuentry 'Veyra OS' --class veyra ")
    stop = source.index("menuentry 'Windows 11' --class windows ", start)
    return source[:start] + silent_body(source[start:stop]) + source[stop:]


def compose(source, uuid):
    # Retain the generated header, filesystem search, microcode and kernel options.
    match = re.search(r"(?m)^(menuentry|submenu) [^\n]+\{\s*$", source)
    require(match and match[1] == "menuentry" and "--class gnu-linux" in match[0],
            "Первая запись должна быть стандартной Arch Linux.")
    header = source[:match.start()]
    require("### BEGIN /etc/grub.d/10_linux ###" in header and
            not re.search(r"(?m)^\s*(menuentry|submenu|password\w*|set\s+superusers)\b", header),
            "Нестандартное или защищённое меню. Остановлено.")
    end = re.search(r"(?m)^}[ \t]*$", source[match.end():])
    require(end, "Не найдена граница записи Linux.")
    body = source[match.end():match.end()+end.end()]
    require(re.search(r"(?m)^\s*linux\s+/(?:boot/)?vmlinuz-linux\s+.*\broot=", body)
            and re.search(r"(?m)^\s*initrd\s+.*?/initramfs-linux\.img(?:\s|$)", body),
            "Не распознаны ядро linux, root или initramfs.")
    return header + """
# Veyra Frost. Original configuration stays available under Other options.
insmod all_video
insmod gfxterm
insmod gfxmenu
insmod png
set gfxmode=1280x720,1024x768,auto
if loadfont $prefix/veyra-frost/veyra.pf2; then
    terminal_output gfxterm
    set theme=$prefix/veyra-frost/theme.txt
    export theme
fi
set default=0
set timeout_style=menu
set timeout=5
menuentry 'Veyra OS' --class veyra --class gnu-linux --id veyra {
""" + silent_body(body) + """
menuentry 'Windows 11' --class windows --id veyra-windows {
    insmod part_gpt
    insmod fat
    insmod chain
    if search --no-floppy --fs-uuid --set=root """ + uuid + """; then
        chainloader /EFI/Microsoft/Boot/bootmgfw.efi
    fi
}
menuentry 'Другие варианты' --class recovery --id veyra-original {
    unset theme
    configfile $prefix/veyra-frost/original.cfg
}
"""


def replace(candidate, old):
    sp.run(["grub-script-check", candidate], check=True)
    require(CFG.read_bytes() == old and not CFG.is_symlink(), "grub.cfg изменился во время проверки.")
    info = CFG.stat()
    os.chown(candidate, info.st_uid, info.st_gid)
    os.chmod(candidate, stat.S_IMODE(info.st_mode))
    os.replace(candidate, CFG)


def preflight():
    require(Path("/sys/firmware/efi").is_dir() and os.uname().machine == "x86_64",
            "Требуется x86_64 UEFI.")
    for path in (CFG, Path("/boot/vmlinuz-linux"), Path("/boot/initramfs-linux.img")):
        require(path.stat().st_size > 0, f"Пустой файл {path}")
    require(shutil.disk_usage(CFG.parent).free > 16 * 1024**2, "Мало места в /boot.")
    sp.run(["grub-script-check", CFG], check=True)
    return windows()


def fullscreen_terminal(tmp):
    theme = STATE / "theme.txt"
    require(not theme.is_symlink() and theme.is_file(), "Нет обычного файла темы Frost.")
    old = theme.read_bytes()
    new = (HERE / "theme.txt").read_bytes()
    if old == new:
        return
    require(digest(old) == "eea647d8d45d1a08a43f3e9669627eaff0543427f8607fb9845f97f9e0939968",
            "Тема Frost изменена вручную, автоматическая замена отменена.")
    candidate = tmp / "theme.txt"
    candidate.write_bytes(new)
    candidate.chmod(0o644)
    require(theme.read_bytes() == old, "Тема изменилась во время проверки.")
    os.replace(candidate, theme)
    print("Терминал Frost переведён в полноэкранный режим.")


def apply(mode, tmp):
    require(not CFG.is_symlink() and CFG.is_file() and not STATE.is_symlink(),
            "Нужен обычный /boot/grub/grub.cfg.")
    old = CFG.read_bytes()
    candidate = tmp / "next.cfg"
    if mode in ("--undo", "--quiet"):
        original = (STATE / "original.cfg").read_bytes()
        before, *allowed = (STATE / "checksums").read_text().split()
        require(digest(original) == before and digest(old) in allowed,
                "Конфигурация изменилась. Автоматический откат остановлен.")
        if mode == "--quiet":
            new = quiet_menu(old.decode()).encode()
            if old == new:
                fullscreen_terminal(tmp)
                print("Тихая загрузка уже настроена.")
                return
            candidate.write_bytes(new)
            sp.run(["grub-script-check", candidate], check=True)
            fullscreen_terminal(tmp)
            # Both versions are valid for rollback if interrupted between renames.
            sums = tmp / "sums"
            sums.write_text("\n".join([before, digest(old), digest(new)]) + "\n")
            os.replace(sums, STATE / "checksums")
            replace(candidate, old)
            print("Тихая загрузка включена. Старое меню доступно в «Другие варианты».")
            return
        candidate.write_bytes(original)
        replace(candidate, old)
        STATE.rename(tmp / "restored")
        print("Исходное меню GRUB восстановлено.")
        return
    require(not STATE.exists(), f"Есть копия {STATE}. Повторная установка остановлена.")
    new = compose(old.decode(), preflight()).encode()
    candidate.write_bytes(new)
    sp.run(["grub-script-check", candidate], check=True)
    assets = tmp / "assets"
    sp.run(["bash", HERE / "assets.sh", assets], check=True)
    for name in ("theme.txt", "veyra.pf2", "panel.png", "brand.png", "keys.png",
                 "icons/veyra.png", "icons/windows.png", "icons/recovery.png"):
        require((assets / name).stat().st_size, f"Нет ресурса {name}")
    print("Ядро, initramfs, тема и синтаксис GRUB проверены.")
    if mode == "--check":
        return
    (assets / "original.cfg").write_bytes(old)
    (assets / "checksums").write_text(digest(old) + "\n" + digest(new) + "\n")
    assets.chmod(0o700)
    require(not STATE.exists(), "Установка уже выполняется.")
    assets.rename(STATE)
    try:
        os.sync()
        replace(candidate, old)
    except Exception:
        if CFG.read_bytes() == old:
            STATE.rename(assets)
        raise
    print("Установлено. Откат командой veyra boot --undo")


if __name__ == "__main__":
    try:
        require(os.geteuid() == 0 and sys.argv[1:] in ([], ["--undo"], ["--check"], ["--quiet"]),
                "Запускай через veyra boot.")
        with tempfile.TemporaryDirectory(dir=CFG.parent, prefix=".frost-") as directory:
            apply(sys.argv[1] if len(sys.argv) > 1 else "", Path(directory))
    except (OSError, ValueError, sp.CalledProcessError) as error:
        sys.exit(f"Veyra Boot: {error}")
