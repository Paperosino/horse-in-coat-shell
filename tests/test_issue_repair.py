"""Exercise user service repairs in a temporary directory, without modifying systemd."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch, call

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'shell/assets'))
import issue_repair as helper


class RepairTest(unittest.TestCase):
    unit='app-org.example.Stream.service'

    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        for key in ('USER','VENDOR'):
            folder=Path(tmp.name)/key
            folder.mkdir()
            self.enterContext(patch.object(helper,key,folder))
        self.local=helper.USER/self.unit
        self.vendor=helper.VENDOR/self.unit
        self.vendor.write_text('[Service]\nExecStart=/usr/bin/true\n\nRestart=on-failure\n')
        self.old='[Service]\nExecStart=flatpak run --command=true org.example.Stream\nExecStop=flatpak kill org.example.Stream\nRestart=on-failure\n'
        self.local.write_text(self.old)
        self.info={'ActiveState':'failed','Result':'exit-code','FragmentPath':str(self.local)}
        self.state=self.enterContext(patch.object(helper,'state',return_value=self.info))
        self.flatpak=self.enterContext(patch.object(helper,'run',return_value=''))
        self.ctl=self.enterContext(patch.object(helper,'ctl'))

    def test_only_exact_obsolete_override(self):
        self.assertEqual(helper.repair(self.unit,'flatpak','inspect')['candidate'],'restore')
        self.flatpak.return_value='org.example.Stream\n'
        self.assertFalse(helper.repair(self.unit,'flatpak','inspect')['candidate'])
        self.flatpak.return_value=''
        self.local.write_text(self.old+'Environment=APP_CUSTOM=1\n')
        self.assertTrue(helper.repair(self.unit,'flatpak','restore')['changed'])
        self.assertTrue(self.local.exists())
        self.ctl.assert_not_called()

    def test_recheck_and_reset(self):
        self.info['Result']='start-limit-hit'
        self.local.unlink()
        self.assertEqual(helper.repair(self.unit,'start-limit-hit','inspect')['candidate'],'reset')
        self.info['ActiveState']='active'
        self.assertTrue(helper.repair(self.unit,'start-limit-hit','reset')['changed'])
        self.ctl.assert_not_called()
        self.info['ActiveState']='failed'
        self.assertTrue(helper.repair(self.unit,'start-limit-hit','reset')['done'])
        self.ctl.assert_called_once_with('reset-failed',self.unit)

    def test_backup(self):
        restored={'ActiveState':'inactive','FragmentPath':str(self.vendor)}
        self.state.side_effect=[self.info,restored,restored]
        result=helper.repair(self.unit,'flatpak','restore')
        self.assertEqual(Path(result['backup']).read_text(),self.old)
        self.assertFalse(self.local.exists())
        self.ctl.assert_called_once_with('daemon-reload')

    def test_rollback(self):
        self.ctl.side_effect=[subprocess.TimeoutExpired('systemctl',6),None]
        with self.assertRaises(subprocess.TimeoutExpired):
            helper.repair(self.unit,'flatpak','restore')
        self.assertEqual(self.local.read_text(),self.old)
        self.assertEqual(self.ctl.call_args_list,[call('daemon-reload')]*2)

    def test_user_services(self):
        unit = 'wireplumber.service'
        self.info.update(LoadState='loaded', UnitFileState='enabled', NeedDaemonReload='yes')
        self.assertEqual(helper.repair(unit,'exit','inspect')['candidate'],'reload')
        self.state.side_effect = [self.info, dict(self.info,NeedDaemonReload='no')]
        self.assertTrue(helper.repair(unit,'exit','reload')['done'])
        self.ctl.assert_called_once_with('daemon-reload')
        self.info.update(NeedDaemonReload='no')
        self.state.side_effect = [self.info,self.info,dict(self.info,ActiveState='active')]
        self.assertEqual(helper.repair(unit,'exit','inspect')['candidate'],'start')
        self.assertTrue(helper.repair(unit,'exit','start')['done'])
        self.ctl.assert_called_with('start',unit)
        self.state.side_effect = None
        self.info.update(UnitFileState='disabled')
        self.assertTrue(helper.repair(unit,'exit','start')['changed'])
        self.assertTrue(helper.repair(self.unit,'exit','start')['changed'])

    def test_folder(self):
        base = helper.USER/'applications'
        base.mkdir()
        path = base/'example.desktop'
        source = '[Desktop Entry]\nType=Application\nName=Probe\nExec=/usr/bin/true\nPath='+str(base/'gone')+'\n'
        path.write_text(source)
        with patch.dict(helper.os.environ,XDG_DATA_HOME=str(helper.USER)):
            self.assertEqual(helper.repair('example','folder','inspect')['candidate'],'folder')
            (base/'gone').mkdir()
            self.assertFalse(helper.repair('example','folder','folder'))
            (base/'gone').rmdir()
            result = helper.repair('example','folder','folder')
            self.assertEqual(Path(result['backup']).read_text(),source)
            self.assertNotIn('Path=',path.read_text())
            self.assertIn('Exec=/usr/bin/true',path.read_text())
            path.unlink()
            path.symlink_to(self.local)
            self.assertFalse(helper.repair('example','folder','folder'))

    def test_relink(self):
        from gi.repository import GioUnix
        base = helper.USER/'autostart'
        base.mkdir()
        dest = base/'example.desktop'
        appfile = helper.USER/'example.desktop'
        prefix = '[Desktop Entry]\nType=Application\nName=Example\nExec='
        appfile.write_text(prefix+'/usr/bin/true\n')
        app = GioUnix.DesktopAppInfo.new_from_filename(str(appfile))
        dest.write_text(prefix+'/usr/bin/gio launch "/missing/example.desktop"\n')
        unit = 'app-example@autostart.service'
        with patch.dict(helper.os.environ,XDG_CONFIG_HOME=str(helper.USER)), patch.object(GioUnix.DesktopAppInfo,'new',return_value=app):
            self.assertEqual(helper.repair(unit,'exit','inspect')['candidate'],'relink')
            self.assertTrue(helper.repair(unit,'exit','relink')['done'])
            self.assertIn(str(appfile),dest.read_text())
            self.ctl.assert_called_once_with('daemon-reload')

    def test_no_arbitrary_units(self):
        for unit in ('app-../a.service','--help','hic-session.service','app-*.service'):
            self.assertFalse(helper.repair(unit,'start-limit-hit','reset'))
        self.state.assert_not_called()


if __name__=='__main__':
    unittest.main()
