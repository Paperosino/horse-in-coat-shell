"""The wrapper, CLI and diagnostics must not impersonate a crash relaunch."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class CrashEnvironment(unittest.TestCase):
    def test_child_launches(self):
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            binary = data / "qs/bin/hics-qs"
            binary.parent.mkdir(parents=True)
            binary.write_text("#!/bin/sh\nenv\n")
            binary.chmod(0o755)
            (data / "python3").symlink_to(binary)
            env = dict(os.environ, PATH=directory + ":" + os.environ["PATH"],
                       HICS_DATA_DIR=directory, HICS_SAFE_MODE="1",
                       __QUICKSHELL_CRASH_INFO_FD="12", __QUICKSHELL_CRASH_SIGNAL="11",
                       __QUICKSHELL_CRASH_DUMP_PID="123")
            for name in ("hics-shell", "hics", "hics-doctor"):
                result = subprocess.check_output(["bash", ROOT / "distribution/bin" / name, "doctor"],
                                                 env=env, text=True)
                self.assertNotIn("__QUICKSHELL_CRASH_", result)
                self.assertIn("HICS_DATA_DIR=" + directory, result)
