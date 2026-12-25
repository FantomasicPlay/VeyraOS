import json
import unittest
from unittest.mock import patch
import devices

UUID = "00112233-4455-6677-8899-aabbccddeeff"


class Devices(unittest.TestCase):
    @patch("devices.run")
    def test_audio(self, run):
        run.side_effect = [json.dumps([{"name":"out.monitor"}, {"name":"mic", "description":"Вход"}]), "mic"]
        self.assertEqual(devices.audio("source"), [devices.row("mic", "Вход", True, "По умолчанию")])

    @patch("devices.run")
    def test_nearby(self, run):
        run.return_value = "no:89:WPA2:Home:5G\nyes:65:WPA2:Home:5G\nno:19:--:Cafe\nno:11:WPA2:"
        rows = devices.nearby()
        self.assertEqual([r["label"] for r in rows], ["Home:5G", "Cafe"])
        self.assertTrue(rows[0]["active"])
        self.assertFalse(rows[1]["available"])

    @patch("devices.run")
    def test_profile_uuid(self, run):
        run.side_effect = [UUID + ":802-11-wireless::A: $HOME\n" + UUID + ":ethernet:eth0:E", ""]
        devices.apply("saved", UUID)
        run.assert_called_with("nmcli","-w","18","connection","up","uuid",UUID,timeout=20)

    @patch("devices.run")
    def test_disconnected_device(self, run):
        run.return_value = "[]"
        with self.assertRaises(ValueError):
            devices.apply("sink", "gone")
        self.assertEqual(run.call_count, 1)

    @patch("devices.run")
    def test_profiles(self, run):
        run.side_effect = ["balanced", "* balanced:\n    Driver: test\n  power-saver:\n    Driver: test"]
        rows = devices.profiles()
        self.assertEqual([r["key"] for r in rows], ["power-saver", "balanced"])
        self.assertTrue(rows[1]["active"])

    @patch("devices.run")
    def test_bluetooth(self, run):
        addr = "00:11:22:33:44:55"
        run.side_effect = ["Powered: yes", "Device "+addr+" Buds", "Device "+addr+" Buds", ""]
        devices.apply("bluetooth", "disconnect:"+addr)
        run.assert_called_with("bluetoothctl", "--timeout", "12", "disconnect", addr, timeout=15)

    @patch("devices.run")
    def test_no_adapter(self, run):
        run.return_value = "No default controller available"
        self.assertEqual(devices.main("bluetooth"), {"error":"query"})

    @patch("devices.run")
    def test_stale_toggle(self, run):
        run.return_value = "Powered: no"
        self.assertEqual(devices.main("bluetooth", "off"), {"error":"change"})
        self.assertEqual(run.call_count, 1)

    def test_invalid_page(self):
        self.assertEqual(devices.main("unknown"), {"error":"query"})


if __name__ == "__main__":
    unittest.main()
