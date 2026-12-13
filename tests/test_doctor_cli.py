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
