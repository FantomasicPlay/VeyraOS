"""Run with python3 boot/frost/test_install.py. Never accesses host boot files."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import install as boot

SOURCE = """### BEGIN /etc/grub.d/10_linux ###
menuentry 'Arch Linux' --class arch --class gnu-linux --class os $menuentry_id_option 'gnulinux-simple-abc' {
    search --no-floppy --fs-uuid --set=root abc
    linux /boot/vmlinuz-linux root=UUID=abc rw quiet splash
    initrd /boot/amd-ucode.img /boot/initramfs-linux.img
}
submenu 'Advanced' {
}
"""


class Frost(unittest.TestCase):
    def test_entries(self):
        new = boot.compose(SOURCE, "ABCD-1234")
        for line in SOURCE.split("{", 1)[1].split("}", 1)[0].splitlines():
            if line.strip():
                self.assertIn(line, new)
        self.assertIn("loglevel=3 systemd.show_status=error", new)
        self.assertEqual(boot.quiet_menu(new), new)
        self.assertIn("set timeout=5", new)
        self.assertEqual(new.count("menuentry '"), 3)
        self.assertIn("--set=root ABCD-1234", new)
        self.assertIn("configfile $prefix/veyra-frost/original.cfg", new)

    def test_quiet(self):
        noisy = SOURCE.replace("    linux ", "    echo 'loading'\n    linux ").replace(
            "    initrd ", "    echo 'ramdisk'\n    initrd ")
        new = boot.compose(noisy, "ABCD-1234")
        self.assertNotIn("echo ", new)
        self.assertIn("amd-ucode.img /boot/initramfs-linux.img", new)
        self.assertEqual(new.count("quiet splash"), 1)

    def test_refuse(self):
        for bad in ("", SOURCE.replace("root=", "other="),
                    SOURCE.replace("initramfs-linux.img", "unknown"),
                    "set superusers=admin\n" + SOURCE):
            with self.assertRaises(ValueError):
                boot.compose(bad, "ABCD-1234")

    def test_transaction(self):
        with tempfile.TemporaryDirectory() as d:
            base = Path(d)
            cfg = base / "grub.cfg"
            cfg.write_bytes(SOURCE.encode())
            state = base / "veyra-frost"
            assets = base / "assets"
            def mock_run(args, **kw):
                if str(args[0]) == "bash":
                    (assets / "icons").mkdir(parents=True)
                    for name in ("theme.txt", "veyra.pf2", "panel.png", "brand.png", "keys.png",
                                 "icons/veyra.png", "icons/windows.png", "icons/recovery.png"):
                        (assets / name).write_bytes(b"test")
            with patch.object(boot, "CFG", cfg), patch.object(boot, "STATE", state), \
                 patch.object(boot, "preflight", return_value="ABCD-1234"), \
                 patch.object(boot.sp, "run", side_effect=mock_run), \
                 patch.object(boot.os, "chown", create=True), patch.object(boot.os, "sync", create=True):
                for mode in ("--check", ""):
                    tmp = base / (mode or "apply")
                    tmp.mkdir()
                    assets = tmp / "assets"
                    boot.apply(mode, tmp)
                    if mode == "--check":
                        self.assertEqual(cfg.read_bytes(), SOURCE.encode())
                        self.assertFalse(state.exists())
                installed = cfg.read_bytes()
                self.assertIn(b"set timeout=5", installed)
                previous = installed.replace(b" loglevel=3", b"")
                cfg.write_bytes(previous)
                (state / "checksums").write_text(boot.digest(SOURCE.encode()) + "\n" + boot.digest(previous))
                theme = (boot.HERE / "theme.txt").read_bytes()
                start = theme.index(b"# Avoid the default")
                end = theme.index(b"\n\n+ image", start)
                (state / "theme.txt").write_bytes(theme[:start] + theme[end+1:])
                boot.apply("--quiet", base)
                self.assertEqual((state / "theme.txt").read_bytes(), theme)
                boot.apply("--quiet", base)
                (state / "theme.txt").write_bytes(b"custom")
                with self.assertRaises(ValueError):
                    boot.apply("--quiet", base)
                self.assertEqual((state / "theme.txt").read_bytes(), b"custom")
                installed = cfg.read_bytes()
                self.assertIn(b"loglevel=3", installed)
                cfg.write_bytes(installed + b"# manual")
                with self.assertRaises(ValueError):
                    boot.apply("--undo", base)
                cfg.write_bytes(installed)
                boot.apply("--undo", base)
                self.assertEqual(cfg.read_bytes(), SOURCE.encode())


if __name__ == "__main__":
    unittest.main()
