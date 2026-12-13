import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ConfigOwnerTest(unittest.TestCase):
    def test_read_only_ownership(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            config = base / "config"
            data = base / "data"
            state = base / "state"
            env = dict(os.environ, HOME=directory, HICS_DATA_DIR=str(data),
                       HICS_SHELL_DIR=str(ROOT/"shell"), XDG_CONFIG_HOME=str(config),
                       XDG_STATE_HOME=str(state))
            (data/"defaults/hics").mkdir(parents=True)
            source = data/"defaults/hics/shell.json"
            source.write_text("{}")
            (config/"legacy").mkdir(parents=True)
            (config/"hics").symlink_to("legacy")
            local = config/"hics/shell.json"
            cmd = ["bash", ROOT/"distribution/bin/hics","owner","--json"]
            def report(*args):
                return json.loads(subprocess.check_output([*cmd,*args],env=env, text=True))
            self.assertFalse(report(local)[0]["exists"])
            self.assertFalse(local.exists())
            local.write_text("{}")
            self.assertEqual(report(local)[0]["owner"],"seed")
            local.write_text('{"custom":true}')
            self.assertEqual(report(local)[0]["owner"],"forked")
            link = config/"hics/linked"
            link.symlink_to(source)
            self.assertEqual(report(link)[0]["owner"],"hics")
            self.assertTrue(report("--map"))
            self.assertFalse(state.exists())
            self.assertEqual(local.read_text(),'{"custom":true}')

            local.write_text("{}")
            subprocess.run([*cmd[:2],"materialize","shell.json","--apply"],env=env,check=True,capture_output=True)
            source.write_text('{"new":1}')
            row=report(local)[0]
            self.assertEqual((row["owner"],row["baseStatus"],row["nextAction"]),("seed","outdated","update"))
            local.write_text('{"new":2}')
            row=report(local)[0]
            self.assertEqual((row["owner"],row["nextAction"]),("forked","conflict"))
            self.assertEqual(local.read_text(),'{"new":2}')
            (state/"hics/materialized/manifest.json").write_text("broken")
            self.assertEqual(report(local)[0]["baseStatus"],"unavailable")
