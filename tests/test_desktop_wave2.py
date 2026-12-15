import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/"shell/assets"))
import bluetooth_audio
import launcher_script


class DesktopIntegrations(unittest.TestCase):
    def test_wireplumber_ownership(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory)/"test.conf"
            self.assertTrue(bluetooth_audio.configure(target,"enable")["enabled"])
            self.assertIn("enable-msbc = true",target.read_text())
            self.assertFalse(bluetooth_audio.configure(target,"disable")["enabled"])
            target.write_text("custom")
            for action in ("enable","disable"):
                with self.assertRaises(ValueError):
                    bluetooth_audio.configure(target,action)
            self.assertEqual(target.read_text(),"custom")

    def test_script_protocol(self):
        first = launcher_script.parse("\0prompt\x1fMenu\n\0data\x1f123\na\0display\x1fA\x1finfo\x1fb\n")
        self.assertEqual(first["rows"],[dict(value="a",label="A",info="b")])
        program = 'import os,sys;print(os.environ["ROFI_RETV"],os.getenv("ROFI_INFO","-"),os.getenv("ROFI_DATA","-"),*sys.argv[1:])'
        request = dict(argv=[sys.executable,"-c",program])
        self.assertEqual(launcher_script.run(request)["rows"][0]["label"],"0 - -")
        request.update(selected="a; echo 1",info="b",data=first["data"])
        self.assertEqual(launcher_script.run(request)["rows"][0]["label"],"1 b 123 a; echo 1")

    def test_script_limits(self):
        for code in ['print("A"*300000)','import time;time.sleep(3)','raise SystemExit(1)']:
            with self.assertRaises((ValueError,subprocess.TimeoutExpired)):
                launcher_script.run(dict(argv=[sys.executable,"-c",code]),.4)

    def test_sound_catalogue(self):
        data = (ROOT/"shell/services/FeedbackSchema.js").read_text().split("var InterfaceSounds = ")[1]
        rows = json.loads(data.strip().rstrip(";"))
        schema = {row["key"]: row for row in rows}
        self.assertEqual(len(schema), len(rows))
        events = [k for k in schema if schema[k]["type"] == "bool" and k != "quiet"]
        self.assertEqual(len(events), 64)
        for key in ("installStart","installDone","installFail"):
            self.assertGreater(len(set(schema[key+"File"]["default"].split("|"))),1)
        qml = (ROOT/"shell/modules/InterfaceSounds.qml").read_text()
        for event in events:
            self.assertIn('"'+event+'"', qml)
            self.assertIn(event+"Volume", schema)
            self.assertTrue(schema[event+"File"]["default"].startswith("/usr/share/sounds/"))
        for event in ("click", "globalKey", "globalClick", "launcherOpen", "activelayout", "openwindow", "workspace"):
            self.assertFalse(schema[event]["default"])
