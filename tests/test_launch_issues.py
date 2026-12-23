import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'shell/assets'))
import launch_issues as issues
import system_controls


class LaunchIssues(unittest.TestCase):
    def test_sunshine_failed_invocation(self):
        inv='a'*32
        event=dict(USER_UNIT='app-sunshine.service',USER_INVOCATION_ID=inv,
                   __REALTIME_TIMESTAMP='1000',MESSAGE_ID=issues.EXIT,EXIT_CODE='exited',EXIT_STATUS='1')
        logs=[dict(_SYSTEMD_INVOCATION_ID=inv,MESSAGE='ошибка: app/sunshine/x86_64/master не установлен secret')]
        with patch.object(issues,'journal',side_effect=[[event],logs]):
            rows=issues.collect()
        self.assertEqual(rows[0]['key'],'flatpak')
        self.assertNotIn('secret',str(rows))

    def test_extra_causes(self):
        for message,key in [('Could not resolve host','dns'), ('certificate verify failed','certificate'),
                            ('address already in use','port'), ('bad interpreter: no such file','interpreter'),
                            ('PipeWire: connection refused','audio'), ('xdg-desktop-portal not found','portal'),
                            ('Too many open files','files'), ('Failed to initialize EGL','gpu')]:
            self.assertEqual(issues.reason(message),key)
        event=dict(USER_UNIT='pipewire.service',__REALTIME_TIMESTAMP='1000',
                   MESSAGE_ID=issues.EXIT,EXIT_CODE='exited',EXIT_STATUS='226')
        with patch.object(issues,'journal',return_value=[event]):
            self.assertEqual(issues.collect()[0]['key'],'namespace')

    def test_history(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(issues,'FILE',Path(tmp)/'history.json'):
            issues.shell_exit(-11)
            row=issues.save()['rows'][0]
            self.assertEqual(row['key'],'SIGSEGV')
            self.assertEqual(issues.FILE.stat().st_mode & 0o777,0o600)
            issues.save(seen=row['stamp'])
            self.assertEqual(issues.save()['seen'],row['stamp'])
            issues.shell_exit(-11)
            self.assertEqual(len(issues.save()['rows']),1)
            self.assertEqual(len(issues.save([issues.item(str(i),'exit') for i in range(80)])['rows']),issues.LIMIT)

    def test_autostart(self):
        from gi.repository import GioUnix
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ,XDG_CONFIG_HOME=tmp):
            source=Path(tmp)/'An app.desktop'
            source.write_text('[Desktop Entry]\nType=Application\nName=Probe\nExec=/usr/bin/true %U\nTerminal=true\n')
            app=GioUnix.DesktopAppInfo.new_from_filename(str(source))
            with patch.object(GioUnix.DesktopAppInfo,'new',return_value=app):
                system_controls.add_application('org.hics.TestProbe')
                dest=Path(tmp)/'autostart/org.hics.TestProbe.desktop'
                self.assertIn(f'gio launch "{source}"',dest.read_text())
                system_controls.autostart_set(dest.name,False)
                system_controls.add_application('org.hics.TestProbe')
                self.assertIn('Hidden=false',dest.read_text())
                with self.assertRaises(ValueError):
                    system_controls.add_application('../bad')

    def test_skipped_entries(self):
        for entry,key in [
                ({'OnlyShowIn':'TestOther;'},'desktop'),
                ({'NotShowIn':'HICS;'},'desktop'),
                ({'TryExec':'/missing/hics-probe'},'tryexec'),
                ({'X-systemd-skip':'true'},'skip'),
                ({'Exec':'"unfinished'},'invalid'),
                ({'Exec':'/usr/bin/gio launch "/missing/foo bar.desktop"'},'shortcut'),
                ({'Exec':'/usr/bin/true','Path':'/missing/hics-dir'},'folder'),
                ({'Exec':'/usr/bin/true %U'},'')]:
            with self.subTest(entry=entry), patch.dict(os.environ,XDG_CURRENT_DESKTOP='HICS:Hyprland'):
                self.assertEqual(system_controls.startup_blocker(entry),key)

    def test_failure_codes(self):
        self.assertEqual(issues.exit_reason(203,False),'missing')
        self.assertEqual(issues.reason('could not connect to display'),'display')
        self.assertEqual(issues.reason('No space left on device'),'disk')
        self.assertEqual(issues.reason('ошибка: Отказано в доступе'),'permission')
        self.assertEqual(issues.reason('unidentified'),'launch')


if __name__=='__main__':
    unittest.main()
