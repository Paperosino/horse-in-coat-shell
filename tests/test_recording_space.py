"""Exercise recorder backpressure without filling a real filesystem."""
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch, Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'shell/assets'))
import hics_cli as cli


class RecorderSpace(unittest.TestCase):
    def test_status_ignores_invalid_records_and_checks_pending_owner(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(cli, "STATE", Path(tmp)):
            folder = Path(tmp) / "record"
            folder.mkdir()
            status = folder / "status.json"
            pending = folder / "start.json"
            owner = dict(pid=os.getpid(), identity=cli.proc_identity(os.getpid()))
            pending.write_text(json.dumps(dict(owner, state="selecting")))
            for bad in ("[]", "{" * 3000, " " * 65537, '{"pid":null}'):
                status.write_text(bad)
                self.assertEqual(cli.recording_status()["state"], "selecting")
            status.unlink()
            os.mkfifo(status)
            pending.write_text(json.dumps(dict(owner, identity="stale", state="starting")))
            self.assertEqual(cli.recording_status()["state"], "idle")
            status.unlink()
            status.write_text(json.dumps(dict(owner, running=True, paused=True, started=10,
                                              paused_at=20, pause_duration=3)))
            self.assertEqual(cli.recording_status()["elapsed"], 7)

    def test_full_screen_and_region_use_selected_output_buffer_budget(self):
        monitors = [dict(name='A', width=1920, height=1080, focused=True),
                    dict(name='B', width=3840, height=2160, x=1920)]
        with patch.object(cli.subprocess, 'check_output', return_value=json.dumps(monitors)), \
                patch.object(cli.shutil, 'disk_usage') as usage:
            usage.return_value.free = 135 << 20
            with self.assertRaisesRegex(ValueError, '/tmp'):
                cli.recording_output()
            usage.return_value.free = 300 << 20
            self.assertEqual(cli.recording_output(), 'A')
            with self.assertRaisesRegex(ValueError, '/tmp'):
                cli.recording_output('1950,0 100x100')
            usage.return_value.free = 1024 << 20
            self.assertEqual(cli.recording_output('1950,0 100x100'), 'B')

    def test_low_space_finalizes_worker(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(cli, 'STATE', Path(folder)), \
                patch.dict(os.environ, HYPRLAND_INSTANCE_SIGNATURE=''), \
                patch.object(cli.shutil, 'disk_usage', return_value=Mock(free=0)), \
                patch.object(cli.shutil, 'which', return_value=None):
            target = Path(folder)/'result'
            script = ('import signal,sys,pathlib; '
                      'signal.signal(signal.SIGINT, lambda *_:None); '
                      'signal.alarm(5);signal.pause();pathlib.Path(sys.argv[-1]).touch()')
            mask = os.umask(0o077)
            try:
                self.assertEqual(cli.record_worker([sys.executable, '-c', script, '-f', str(target)]), 0)
            finally:
                os.umask(mask)
            self.assertTrue(target.exists())
            self.assertFalse(cli.recording_status()['running'])
            self.assertIn('/tmp', (cli.STATE/'record/recorder.log').read_text())

class SystemAudio(unittest.TestCase):
    def test_uses_monitor_of_default_output(self):
        sources = "1\tusb.microphone\tpulse\n2\tusb.output.monitor\tpulse\n"
        with patch.object(cli.subprocess, "check_output", side_effect=["usb.output\n", sources]):
            self.assertEqual(cli.system_audio_monitor(), "usb.output.monitor")

    def test_missing_monitor_never_falls_back_to_microphone(self):
        with patch.object(cli.subprocess, "check_output", side_effect=["usb.output\n", "1\tusb.microphone\tpulse\n"]):
            with self.assertRaises(ValueError):
                cli.system_audio_monitor()
