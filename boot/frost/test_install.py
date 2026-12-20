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
        self.assertIn(SOURCE.split("{", 1)[1].split("}", 1)[0], new)
        self.assertIn("set timeout=5", new)
        self.assertEqual(new.count("menuentry '"), 3)
        self.assertIn("--set=root ABCD-1234", new)
        self.assertIn("configfile $prefix/veyra-frost/original.cfg", new)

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
                cfg.write_bytes(installed + b"# manual")
                with self.assertRaises(ValueError):
                    boot.apply("--undo", base)
                cfg.write_bytes(installed)
                boot.apply("--undo", base)
                self.assertEqual(cfg.read_bytes(), SOURCE.encode())


if __name__ == "__main__":
    unittest.main()
