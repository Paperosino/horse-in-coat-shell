"""Hyprlang data import and rollback without a live compositor."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ASSETS = Path(__file__).resolve().parents[1]/"shell/assets"
sys.path.insert(0, str(ASSETS))
import hypr_import


class HyprImportTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.base = Path(directory.name)
        self.config = self.base/"hics"
        self.config.mkdir()
        (self.config/"hypr-user.lua").write_text('dofile("local.lua")')
        self.source = self.base/"external.conf"
        self.source.write_text("general {\n gaps_in = 8\n}\nexec-once = ignored\nsource = other.conf\n"
                               "decoration {\n blur {\n enabled = true\n }\n}\ninput:repeat_rate = 37\n")
        self.local = self.config/"local.lua"
        self.state = self.base/"state/hics"

    def cli(self, *args, status=0):
        env = dict(os.environ, HOME=str(self.base), XDG_CONFIG_HOME=str(self.base),
                   XDG_STATE_HOME=str(self.base/"state"), PYTHONDONTWRITEBYTECODE="1")
        result = subprocess.run([sys.executable, ASSETS/"hics_cli.py", "import-hyprland", *args],
                                capture_output=True, text=True, env=env, timeout=5)
        self.assertEqual(result.returncode, status, result.stderr + result.stdout)
        return json.loads(result.stdout) if result.stdout else {}

    def test_preview_apply_undo(self):
        initial = b'-- local\nhl.config({general={gaps_in=14}})\n'
        self.local.write_bytes(initial)
        plan = self.cli(self.source)
        self.assertFalse(self.state.exists())
        self.assertEqual(plan["conflicts"], ["general.gaps_in"])
        self.assertEqual(plan["skippedLines"], [4,5])
        self.assertEqual(plan["settings"], {"decoration.blur.enabled": True, "input.repeat_rate":37})
        self.cli(self.source, "--apply", plan["token"])
        data = self.local.read_bytes()
        self.assertTrue(data.startswith(initial))
        self.assertNotIn(b"exec", data)
        self.assertNotIn(b"source", data)
        self.assertIn(b"repeat_rate = 37", data)
        self.assertIn(b"enabled = true", data)
        undo = self.cli("--undo")
        self.assertEqual(self.local.read_bytes(), data)
        self.cli("--undo","--apply",undo["token"])
        self.assertEqual(self.local.read_bytes(),initial)

    def test_only_and_new_file(self):
        args = [self.source, "--only", "general.gaps_in"]
        self.cli(*args, "--apply", self.cli(*args)["token"])
        self.assertNotIn("repeat_rate", self.local.read_text())
        self.cli("--undo", "--apply", self.cli("--undo")["token"])
        self.assertFalse(self.local.exists())

    def test_stale_source_and_destination(self):
        plan = self.cli(self.source)
        self.source.write_text("general:gaps_in = 5\n")
        self.cli(self.source, "--apply", plan["token"], status=1)
        self.assertFalse(self.local.exists())
        plan = self.cli(self.source)
        self.local.write_text("-- edited\n")
        self.cli(self.source, "--apply", plan["token"], status=1)
        self.assertEqual(self.local.read_text(), "-- edited\n")

    def test_undo_refuses_later_edit(self):
        self.cli(self.source, "--apply", self.cli(self.source)["token"])
        plan = self.cli("--undo")
        self.local.write_text("-- keep\n")
        self.cli("--undo", "--apply", plan["token"], status=1)
        self.assertEqual(self.local.read_text(), "-- keep\n")

    def test_bad_values_and_conflicts(self):
        for body in ("general:gaps_in = 1; print(1)", "general:gaps_in = -5", "input {"):
            with self.assertRaises(ValueError):
                hypr_import.parse(body.encode())
        (self.config/"hypr-vars.lua").write_text("return {windowGapsIn=3}")
        self.source.write_text("general:gaps_in=9\ninput:repeat_rate=2\ninput:repeat_rate=3\n")
        plan=self.cli(self.source,status=1)
        self.assertEqual(plan["conflicts"],["general.gaps_in","input.repeat_rate"])
        self.assertNotIn("token",plan)

    def test_backup_survives_failed_write(self):
        import config_materialize
        self.state.mkdir(parents=True)
        backup = self.state/"hypr-import-last.json"
        backup.write_bytes(b"{}")
        args = self.config, self.state, self.source
        plan = hypr_import.execute(*args)
        replace = config_materialize.replace
        def fail(path, data, before):
            if path == self.local:
                raise OSError("write failed")
            replace(path, data, before)
        with patch.object(config_materialize,"replace",fail), self.assertRaises(OSError):
            hypr_import.execute(*args, apply=plan["token"])
        self.assertEqual(backup.read_bytes(),b"{}")

    def test_explicit_override_and_stale_profile(self):
        self.local.write_text("hl.config({general={gaps_in=1}})\n")
        args = [self.source, "--only", "general.gaps_in", "--prefer-import", "general.gaps_in"]
        plan = self.cli(*args)
        self.assertEqual(plan["overrides"], ["general.gaps_in"])
        (self.config/"system.lua").write_text("-- modified")
        self.cli(*args, "--apply", plan["token"], status=1)
        self.cli(*args, "--apply", self.cli(*args)["token"])
        self.assertIn("gaps_in = 8", self.local.read_text())
        self.source.write_text("general:gaps_in=1\ngeneral:gaps_in=2\n")
        self.cli(*args, status=1)

    def test_extended_import(self):
        values, _, _ = hypr_import.parse(b"decoration:blur:popups = yes\ninput:follow_mouse=1\nmisc:middle_click_paste = no")
        self.assertEqual(values, {"decoration.blur.popups": True, "input.follow_mouse": 1,
                                  "misc.middle_click_paste": False})
