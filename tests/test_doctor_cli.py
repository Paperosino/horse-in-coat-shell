import contextlib
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/"shell/assets"))
import diagnostics


class DiagnosticsTest(unittest.TestCase):
    def test_dismissal_and_private_report(self):
        def call(*args):
            with contextlib.redirect_stdout(io.StringIO()) as out:
                code = diagnostics.run_checks(parser.parse_args(["--json",*args]))
                return code, json.loads(out.getvalue())
        def fake():
            return [dict(check="optional",ok=False,optional=True,value=detail),
                    dict(check="required",ok=False,value="private example")]
        parser = diagnostics.argparse.ArgumentParser()
        diagnostics.arguments(parser)
        with tempfile.TemporaryDirectory() as tmp, patch.object(diagnostics,"STATE",Path(tmp)), \
             patch.object(diagnostics,"checks",fake), patch.object(diagnostics,"language",return_value="ru") as lang:
            detail="not installed"
            self.assertEqual(call("--check")[0],1)
            self.assertFalse(list(Path(tmp).iterdir()))
            with self.assertRaises(ValueError):
                call("--dismiss","required")
            self.assertTrue(call("--dismiss","optional")[1][0]["dismissed"])
            detail="not  installed"
            self.assertTrue(call()[1][0]["dismissed"])
            lang.return_value="en"
            self.assertFalse(call()[1][0]["dismissed"])
            lang.return_value="ru"
            detail="another warning"
            self.assertFalse(call()[1][0]["dismissed"])
            self.assertFalse(call("--restore")[1][0]["dismissed"])
            dest=Path(tmp)/"report.txt"
            call("--report",str(dest))
            self.assertEqual(dest.stat().st_mode & 0o777,0o600)
            self.assertNotIn("private example",dest.read_text())
            with self.assertRaises(FileExistsError):
                call("--report",str(dest))


class BootChecks(unittest.TestCase):
    def test_hook_order_dropins_and_dynamic_configuration(self):
        with tempfile.TemporaryDirectory() as tmp:
            etc = Path(tmp)
            self.assertEqual(diagnostics.boot_checks(etc), [])
            base = etc/"mkinitcpio.conf"
            base.write_text("HOOKS=(base systemd kms keyboard sd-vconsole plymouth)")
            (etc/"vconsole.conf").write_text("KEYMAP=us")
            folder = etc/"mkinitcpio.conf.d"
            folder.mkdir()
            (folder/"10-driver.conf").write_text("HOOKS=(${HOOKS[@]/kms/})\nMODULES+=(nvidia nvidia_drm)")
            self.assertEqual([r["ok"] for r in diagnostics.boot_checks(etc)], [True, True])
            base.write_text("HOOKS=(base udev keyboard plymouth keymap)")
            (folder/"20-driver.conf").write_text("MODULES+=(nouveau)")
            self.assertEqual([r["ok"] for r in diagnostics.boot_checks(etc)], [False, False])
            base.write_text('HOOKS=($(echo base))')
            self.assertEqual(diagnostics.boot_checks(etc)[0]["value"], "unknown")
