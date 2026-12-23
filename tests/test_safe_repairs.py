"""Use private XDG roots for the entire notification -> repair -> undo path."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ASSETS = Path(__file__).resolve().parents[1]/'shell/assets'


class SafeRepairs(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.env = dict(os.environ, HOME=tmp.name, XDG_CONFIG_HOME=tmp.name+'/config',
                        XDG_STATE_HOME=tmp.name+'/state', XDG_CACHE_HOME=tmp.name+'/cache',
                        XDG_DATA_HOME=tmp.name+'/data')
        for key in ('FONTCONFIG_FILE','FONTCONFIG_PATH'):
            self.env.pop(key,None)
        self.entry = self.base/'data/applications/Probe.desktop'
        self.entry.parent.mkdir(parents=True)
        self.original = b'[Desktop Entry]\nType=Application\nName=Probe\nExec=/usr/bin/true\nPath="/tmp"\n'
        self.entry.write_bytes(self.original)

    def call(self,*args,**payload):
        command = [sys.executable,str(ASSETS/'launch_issues.py'),*args]
        output = subprocess.check_output(command,env=self.env,input=json.dumps(payload),text=True,timeout=8)
        row = json.loads(output)
        self.assertNotIn('error',row)
        self.assertNotIn('repairUnavailable',row)
        return row

    def fix(self):
        return self.call('record','--automatic',name='Probe',message='working directory')

    def test_roundtrip(self):
        receipt, = self.fix()['repairs']
        self.assertEqual(receipt['action'],'desktop_path')
        self.assertIn(b'Path=/tmp',self.entry.read_bytes())
        self.assertNotIn('Exec=',json.dumps(receipt))
        self.assertEqual((self.base/'state/hics/repair-backups'/receipt['id']).stat().st_mode & 0o777,0o600)
        self.assertTrue(self.call('undo',receipt['id'])['undone'])
        self.assertEqual(self.entry.read_bytes(),self.original)
        self.assertFalse(self.fix()['repairs'])
        self.assertEqual(self.entry.read_bytes(),self.original)

    def test_edited_after_repair(self):
        receipt, = self.fix()['repairs']
        self.entry.write_bytes(b'changed later')
        self.assertFalse(self.call('undo',receipt['id'])['undone'])
        self.assertEqual(self.entry.read_bytes(),b'changed later')

    def test_disabled_and_locked(self):
        self.call('automatic','off')
        self.assertFalse(self.fix()['repairs'])
        self.call('automatic','on')
        self.assertFalse(self.call('record',name='Probe',message='working directory')['repairs'])
        self.assertEqual(self.entry.read_bytes(),self.original)

    def test_directory_must_be_empty(self):
        (self.base/'cache').mkdir()
        path = self.base/'cache/fontconfig'
        result = self.call('record','--automatic',name='Probe',message=f'Failed to open directory {path}: No such file or directory')
        receipt, = result['repairs']
        self.assertEqual(path.stat().st_mode & 0o777,0o700)
        (path/'data').write_text('keep')
        self.assertFalse(self.call('undo',receipt['id'])['undone'])
        self.assertEqual((path/'data').read_text(),'keep')
        (path/'data').unlink()
        self.assertTrue(self.call('undo',receipt['id'])['undone'])
        self.assertFalse(path.exists())

    def test_never_fix_autostart_or_symlinks(self):
        path = self.base/'config/autostart/Probe.desktop'
        path.parent.mkdir(parents=True)
        path.write_bytes(self.original)
        self.entry.unlink()
        self.entry.symlink_to(path)
        self.assertFalse(self.fix()['repairs'])
        self.assertFalse(self.call('record','--automatic',name='app-Probe@autostart.service',message='working directory')['repairs'])
        self.assertEqual(path.read_bytes(),self.original)
