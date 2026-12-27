"""Exercise recorder backpressure without filling a real filesystem."""
import json
import os
import socket
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch, Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'shell/assets'))
import hics_cli as cli


class RecorderSpace(unittest.TestCase):
    def test_explicit_start_never_stops_existing_capture(self):
        args = cli.parser().parse_args(["record", "--start", "-r", "20,30 800x450", "-s"])
        self.assertEqual(args.region, "20,30 800x450")
        self.assertTrue(args.sound)
        with patch.object(cli, "recording_status") as status, patch.object(cli, "signal_recording") as send, patch.object(cli, "start_recording") as start:
            for state in ("selecting", "starting", "paused", "recording"):
                status.return_value = dict(state=state, running=state in ("paused", "recording"), paused=state=="paused")
                cli.record_command(args)
            send.assert_not_called()
            start.assert_not_called()
            status.return_value = dict(state="idle", running=False)
            cli.record_command(args)
            start.assert_called_once_with(args)

    def test_stop_does_not_wait_for_replacement_recording(self):
        first = dict(running=True, paused=False, pid=42, identity="first")
        replacement = dict(first, identity="next")
        with patch.object(cli, "recording_status", side_effect=[first, replacement]), patch.object(cli, "signal_recording") as send:
            cli.record_command(cli.parser().parse_args(["record", "--stop"]))
            send.assert_called_once_with(first, cli.signal.SIGINT)

    def test_pause_write_failure_restores_process_state(self):
        for paused in (False, True):
            with self.subTest(paused=paused):
                data = dict(running=True, paused=paused, paused_at=100, started=50)
                with patch.object(cli, "recording_status", return_value=data), patch.object(cli, "signal_recording") as send, \
                     patch.object(cli.themes, "atomic_json", side_effect=OSError("disk full")):
                    with self.assertRaisesRegex(OSError, "disk full"):
                        cli.record_command(cli.parser().parse_args(["record", "--pause"]))
                    expected = [cli.signal.SIGSTOP, cli.signal.SIGCONT]
                    self.assertEqual([call.args[1] for call in send.call_args_list], expected[::-1] if paused else expected)
                    self.assertEqual(data["paused"], paused)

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

    def test_recorder_info_can_arrive_in_short_reads(self):
        reader, writer = os.pipe()
        with os.fdopen(reader, 'rb'), os.fdopen(writer, 'wb') as out:
            out.write(b'{\n    "child-pid": 123456,\n    "mnt-namespace": 42\n}\n')
            out.close()
            read = os.read
            with patch.object(cli.os, 'read', side_effect=lambda fd, size: read(fd, min(size, 3))):
                self.assertEqual(cli.recorder_child_pid(reader), 123456)

    def test_recorder_info_rejects_bad_responses_and_stalled_writer(self):
        for payload in (b'', b'{"child-pid":12', b'[]', b'{}', b'{"child-pid":true}',
                        b'{"child-pid":-1}', b'{"child-pid":42}' + b' ' * 4096):
            with self.subTest(length=len(payload)):
                reader, writer = socket.socketpair()
                with reader, writer:
                    writer.sendall(payload)
                    writer.shutdown(socket.SHUT_WR)
                    with self.assertRaises(ValueError):
                        cli.recorder_child_pid(reader.fileno())
        reader, writer = os.pipe()
        with os.fdopen(reader, 'rb'), os.fdopen(writer, 'wb') as out:
            out.write(b'{"child-pid":123')
            out.flush()
            with self.assertRaisesRegex(ValueError, 'Timed out'):
                cli.recorder_child_pid(reader, timeout=0.05)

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
                result = cli.record_worker([sys.executable, '-c', script, '-f', str(target)])
                log = (cli.STATE/'record/recorder.log').read_text()
                self.assertEqual(result, 0, log)
            finally:
                os.umask(mask)
            self.assertTrue(target.exists())
            self.assertFalse(cli.recording_status()['running'])
            self.assertIn('/tmp', log)

class SystemAudio(unittest.TestCase):
    def test_uses_monitor_of_default_output(self):
        sources = json.dumps([{"name": "other", "monitor_source": "other.monitor"},
                              {"name": "usb.output", "monitor_source": "custom.loopback"}])
        with patch.object(cli.subprocess, "check_output", side_effect=["usb.output\n", sources]):
            self.assertEqual(cli.system_audio_monitor(), "custom.loopback")

    def test_missing_monitor_never_falls_back_to_microphone(self):
        for reply in ("invalid", "null", '[{"name":"other","monitor_source":"other.monitor"}]',
                      '[{"name":"usb.output","monitor_source":null}]'):
            with self.subTest(reply=reply), patch.object(cli.subprocess, "check_output",
                                                         side_effect=["usb.output\n", reply]):
                with self.assertRaises(ValueError):
                    cli.system_audio_monitor()
