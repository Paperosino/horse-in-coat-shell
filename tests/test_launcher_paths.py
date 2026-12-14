"""The selected installation prefix must be inherited by Python helpers."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
ROOT=Path(__file__).resolve().parents[1]
class LauncherPathsTests(unittest.TestCase):
    def test_system_prefix_is_exported_to_helpers_and_shell(self):
        with tempfile.TemporaryDirectory(prefix='hics-launcher-paths-') as directory:
            base=Path(directory);prefix=base/'package';assets=prefix/'shell/assets';assets.mkdir(parents=True)
            (assets/'migrate_branding.py').write_text('')
            report='import os\nprint(os.environ.get("HYPRSTACK_DATA_DIR","missing"))\n'
            for name in ('diagnostics.py','hics_cli.py'):(assets/name).write_text(report)
            qs=prefix/'qs/bin/hics-qs';qs.parent.mkdir(parents=True);qs.write_text('#!/usr/bin/python3\n'+report);qs.chmod(0o700)
            env={k:v for k,v in os.environ.items() if not k.startswith(('HICS_','HYPRSTACK_'))}
            for name in ('hics','hics-doctor','hics-shell'):
                with self.subTest(launcher=name):
                    source=(ROOT/'distribution/bin'/name).read_text().replace('/usr/share/hics',str(prefix))
                    path=base/name;path.write_text(source)
                    result=subprocess.run(['bash',str(path)],env=env,capture_output=True,text=True,check=True,timeout=5)
                    self.assertEqual(result.stdout.strip(),str(prefix))

    def test_restart_delegates_to_matching_session_only(self):
        import sys
        from unittest.mock import patch
        with patch.object(sys, 'path', [str(ROOT/'shell/assets'), *sys.path]):
            import hics_cli as cli
            import session_runner
            with tempfile.TemporaryDirectory() as tmp:
                lock = Path(tmp)/'session'
                lock.write_text('1234')
                with patch.object(session_runner, 'paths', return_value=(lock, None)), \
                     patch.object(cli, 'shell_path', return_value=Path('/usr/share/hics/shell')), \
                     patch.object(cli, 'run') as run, patch.object(cli.os, 'execvp') as launch, \
                     patch.object(sys, 'argv', ['hics','shell','--restart','--daemon']):
                    run.return_value.stdout = '1234\n'
                    self.assertEqual(cli.main(), 0)
                    run.assert_called_with(['systemctl','--user','restart','hic-session.service'], timeout=25)
                    launch.assert_not_called()
                    run.reset_mock()
                    run.return_value.stdout = '5678\n'
                    self.assertFalse(cli.restart_managed_shell())
                    self.assertEqual(run.call_count, 1)

    def test_standalone_restart_waits_for_exit(self):
        import sys
        from unittest.mock import patch
        with patch.object(sys, 'path', [str(ROOT/'shell/assets'), *sys.path]):
            import hics_cli as cli
            with subprocess.Popen([sys.executable, '-c', 'import sys; sys.stdin.read()'],
                                  stdin=subprocess.PIPE) as child, patch.object(cli, 'run') as run:
                def invoke(command, **kwargs):
                    if command[-1] == '--json':
                        return subprocess.CompletedProcess(command, 0, '[{"pid":%d}]' % child.pid)
                    self.assertEqual(command[-1], 'kill')
                    child.stdin.close()
                run.side_effect = invoke
                cli.stop_standalone_shell()
                self.assertEqual(child.poll(), 0)
