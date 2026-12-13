import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"shell/assets"))
import config_materialize as settings


class MaterializeTest(unittest.TestCase):
    def setUp(self):
        directory=tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.base=Path(directory.name)
        self.config=self.base/"config"
        self.state=self.base/"state"
        self.shipped=self.base/"defaults"
        self.shipped.mkdir()
        self.src=self.shipped/"shell.json"
        self.dst=self.config/self.src.name
        self.src.write_text('{"size": 10,"enabled": true}')

    def execute(self,**options):
        return settings.execute(self.config,self.state,self.shipped,**options)

    def test_no_writes_during_preview(self):
        self.assertEqual(self.execute()[0]["action"],"install")
        self.assertFalse(self.config.exists())
        self.assertFalse(self.state.exists())

    def test_merge_and_park(self):
        self.execute(apply=True)
        self.dst.write_text('{"size": 17,"enabled":true}')
        self.src.write_text('{"size": 10,"enabled":false}')
        self.assertEqual(self.execute(apply=True)[0]["action"],"update")
        self.assertEqual(json.loads(self.dst.read_text()),dict(size=17,enabled=False))
        self.src.write_text('{"size": 18,"enabled":false}')
        self.assertEqual(self.execute(apply=True)[0]["action"],"conflict")
        self.assertEqual(json.loads(self.dst.read_text())["size"],17)
        self.assertEqual(next(self.state.glob("kept-updates/*/shell.json")).read_bytes(),self.src.read_bytes())

    def test_explicit_reset(self):
        self.execute(apply=True)
        overlay=self.config/"user_edits/shell.json"
        overlay.parent.mkdir()
        overlay.write_text('{"size":99}')
        self.execute(apply=True)
        self.assertEqual(overlay.read_bytes(),self.dst.read_bytes())
        self.execute(reset=True,apply=True)
        self.assertFalse(overlay.exists())
        self.assertEqual(self.src.read_bytes(),self.dst.read_bytes())
        self.assertTrue(list(self.state.glob("backups/*/user_edits/shell.json")))

    def test_reject_invalid_or_unmanaged_input(self):
        self.execute(apply=True)
        for name in ("../shell.json","other.json"):
            with self.assertRaises(ValueError):
                self.execute(requested=name,reset=True,apply=True)
        (self.shipped/"invalid.lua").write_text("not a config!")
        with self.assertRaises(subprocess.CalledProcessError):
            self.execute(apply=True)
        self.assertFalse((self.config/"invalid.lua").exists())
        self.dst.unlink()
        self.dst.symlink_to(self.src)
        with self.assertRaises(ValueError):
            self.execute(requested="shell.json",apply=True)

    def test_interrupted_update(self):
        self.execute(apply=True)
        self.src.write_text('{"size":20}')
        with patch.object(settings,"atomic_json",side_effect=OSError("disk full")):
            with self.assertRaises(OSError):
                self.execute(apply=True)
        self.execute(apply=True)
        self.assertEqual(self.dst.read_bytes(),self.src.read_bytes())
