"""Exercise the SSH payload and temporary build without contacting a laptop."""
import ast
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from remote import check


class RemoteTests(unittest.TestCase):
    def test_committed_sources(self):
        _, data = check.snapshot()
        self.assertIn(b"project(", data["CMakeLists.txt"])
        self.assertEqual(set(data), set(check.FILES))
        for name in data:
            self.assertEqual(name, Path(name).name)
            self.assertNotIn(".git", name)
        self.assertTrue(all(name in data for name in ("Labels.js", "Menu.qml", "devices.py", "diagnostics.py")))

    def test_ssh(self):
        data = {"test.qml": "Пример".encode()}
        with patch.object(check, "snapshot", return_value=("revision", data)), \
                patch("subprocess.run") as run:
            run.return_value.returncode = 0
            self.assertEqual(check.run("test@laptop"), 0)
            cmd = run.call_args.args[0]
            self.assertIn("StrictHostKeyChecking=yes", cmd)
            self.assertEqual(cmd[-2], "test@laptop")
            payload = ast.parse(run.call_args.kwargs["input"])
            self.assertEqual(ast.literal_eval(payload.body[-1].value.args[0]), data)
            with self.assertRaises(SystemExit):
                check.run("-oProxyCommand=foo")
            self.assertEqual(run.call_count, 1)
            self.assertEqual(check.run("test@laptop", preview=True), 0)
            payload = ast.parse(run.call_args.kwargs["input"])
            flags = {kw.arg:ast.literal_eval(kw.value) for kw in payload.body[-1].value.keywords}
            self.assertEqual(flags, {"diagnostics":True,"preview":True})

    @unittest.skipUnless(sys.platform.startswith("linux"), "Linux session environment")
    def test_cleanup_and_isolation(self):
        with tempfile.TemporaryDirectory() as home:
            runtime = Path(home)/"run"
            runtime.mkdir()
            env = dict(HOME=home, XDG_RUNTIME_DIR=str(runtime), WAYLAND_DISPLAY="wayland-test")
            with patch.dict(os.environ, env), patch("os.geteuid", return_value=1000), \
                    patch("subprocess.run") as run:
                for fail in (True, False):
                    run.reset_mock()
                    run.side_effect = subprocess.CalledProcessError(1,"cmake") if fail else None
                    if fail:
                        with self.assertRaises(SystemExit):
                            check.check({"test.qml":b""})
                    else:
                        check.check({"test.qml":b""})
                        self.assertEqual(run.call_count, 4)
                        self.assertEqual(run.call_args.args[0][-1], "doctor")
                    for call in run.call_args_list:
                        folder = Path(call.kwargs["cwd"])
                        self.assertEqual(folder.parent, Path(home))
                        self.assertFalse(folder.exists())
                        self.assertEqual(call.kwargs["env"]["ORBITA_POWER_TEST"], "1")
                        self.assertNotIn("--install", call.args[0])
                with self.assertRaises(SystemExit):
                    check.check({"../outside": b"no"})
                self.assertFalse((Path(home)/"outside").exists())
                os.environ.pop("WAYLAND_DISPLAY")
                with self.assertRaises(SystemExit):
                    check.check({})


if __name__ == "__main__":
    unittest.main()
