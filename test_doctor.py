import io
import json
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch

import diagnostics
import veyra


class DoctorTests(unittest.TestCase):
    def probe(self, display="wayland-1", outcome=None):
        data = io.StringIO()
        with patch.dict(veyra.os.environ, {"WAYLAND_DISPLAY":display}), \
             patch("veyra.shutil.which", return_value="/tool"), \
             patch("veyra.sp.run", side_effect=outcome) as run, redirect_stdout(data):
            code = veyra.doctor(True)
        self.assertNotIn("private", data.getvalue())
        return code, json.loads(data.getvalue()), [c.args[0] for c in run.call_args_list]

    def test_optional_devices(self):
        def result(args, **kwargs):
            if args[0] == "bluetoothctl":
                raise veyra.sp.TimeoutExpired(args, 4)
            data = b's "challenge"' if args[-1] == "CanPowerOff" else b"private"
            return veyra.sp.CompletedProcess(args, 0, stdout=data)
        code, rows, calls = self.probe(outcome=result)
        self.assertEqual(code, 0)
        self.assertTrue(any(r["state"]=="timeout" for r in rows))
        self.assertNotIn("PowerOff", [a for call in calls for a in call])
        self.assertTrue(all(call[1]=="get-volume" for call in calls if call[0]=="wpctl"))

    def test_ssh_does_not_start_gui(self):
        code, rows, calls = self.probe("", OSError("private"))
        self.assertEqual(code, 1)
        self.assertFalse(any("--check-ui" in call for call in calls))

    def test_in_process_ui_does_not_launch_itself(self):
        output = io.StringIO()
        with patch.dict(veyra.os.environ, {"WAYLAND_DISPLAY":"wayland-test"}), \
             patch("shutil.which", return_value="/tool"), \
             patch("subprocess.run", side_effect=OSError("private")) as run, redirect_stdout(output):
            self.assertEqual(diagnostics.doctor(True), 1)
        rows = json.loads(output.getvalue())
        self.assertEqual([row["name"] for row in rows[:2]], ["Wayland", "login1"])
        self.assertFalse(any("--check-ui" in call.args[0] for call in run.call_args_list))
        self.assertNotIn("private", output.getvalue())

    def test_missing_tools(self):
        with patch("veyra.shutil.which", return_value=None), redirect_stdout(io.StringIO()):
            self.assertEqual(veyra.doctor(), 1)


if __name__ == "__main__":
    unittest.main()
