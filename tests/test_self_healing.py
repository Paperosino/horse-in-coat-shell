"""Exercise the actual recovery worker without access to the user's session."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ASSETS=Path(__file__).resolve().parents[1]/'shell/assets'


class Recovery(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.env=dict(HOME=tmp.name,PATH=tmp.name+':/usr/bin',PYTHONPATH=str(ASSETS))
        self.config=self.root/'.config'
        self.state=self.root/'.local/state/hics'
        self.state.mkdir(parents=True)
        self.apps=self.root/'.local/share/applications'
        self.apps.mkdir(parents=True)
        self.cache=self.apps/'mimeinfo.cache'
        self.cache.write_bytes(b'broken-private')
        (self.apps/'probe.desktop').write_text('[Desktop Entry]\nName=Probe\nType=Application\nExec=/usr/bin/true\nMimeType=text/plain;\n')

    def worker(self,*args):
        return json.loads(subprocess.check_output([sys.executable,ASSETS/'self_healing.py',*args],env=self.env,timeout=20))

    def test_check_auto_undo_cooldown(self):
        self.assertEqual(self.worker('check')['status']['mime'],'found')
        self.assertEqual(self.cache.read_bytes(),b'broken-private')
        result=self.worker('auto')
        self.assertNotIn('broken-private',json.dumps(result))
        self.assertIn(b'probe.desktop',self.cache.read_bytes())
        self.assertEqual(self.worker('undo',result['events'][0]['id'])['events'][0]['state'],'undone')
        self.assertFalse(self.worker('auto')['events'])
        self.assertEqual(self.cache.read_bytes(),b'broken-private')

    def test_later_changes(self):
        row=self.worker('fix','mime')['events'][0]
        self.cache.write_bytes(b'later')
        self.assertEqual(self.worker('undo',row['id'])['events'][0]['state'],'conflict')
        self.assertEqual(self.cache.read_bytes(),b'later')

    def test_switch_and_symlink(self):
        self.worker('set','mime','off')
        self.assertFalse(self.worker('auto')['events'])
        self.cache.rename(self.root/'private')
        self.cache.symlink_to(self.root/'private')
        self.assertEqual(self.worker('fix','mime')['events'][0]['state'],'failed')
        self.assertEqual(self.cache.read_bytes(),b'broken-private')

    def test_partial_transaction(self):
        (self.state/'scheme.json').write_text(json.dumps({'colours':dict.fromkeys(
            ('surface','onSurface','primary','onPrimary','surfaceContainer','outlineVariant'),'abcdef')}))
        for version in ('3.0','4.0'):
            path=self.config/f'gtk-{version}/hics.css'
            path.parent.mkdir(parents=True)
            path.write_bytes(b'/* Generated from the hics palette. */\n{')
        subprocess.run([sys.executable,'-c',"""import os,self_healing as h
orig=h.replace
def stop(*args):
    orig(*args)
    os._exit(79)
h.replace=stop
h.process('fix','gtk')
"""],env=self.env,check=False)
        self.assertEqual(self.worker('status')['history'][0]['state'],'pending')
        self.assertEqual(self.worker('wake')['events'][0]['state'],'reverted')
        for path in self.config.glob('gtk-*/hics.css'):
            self.assertTrue(path.read_bytes().endswith(b'{'))

    def test_autostart(self):
        stub=self.root/'systemctl'
        stub.write_text('#!/bin/sh\nexit 0\n')
        stub.chmod(0o700)
        path=self.config/'autostart/Probe.desktop'
        path.parent.mkdir(parents=True)
        path.write_text('[Desktop Entry]\nType=Application\nName=Probe\nExec=/usr/bin/true\nPath="/tmp"\n')
        self.assertFalse(self.worker('status')['rules']['autostart'])
        self.assertEqual(self.worker('fix','autostart')['status']['autostart'],'fixed')
        self.assertIn('Path=/tmp',path.read_text())

    def test_session_whitelist(self):
        subprocess.run([sys.executable,'-c',"""import os,socket,healing_session as h
s=socket.socket(socket.AF_UNIX)
s.bind(os.environ['HOME']+'/wayland-7')
os.environ.update(XDG_RUNTIME_DIR=os.environ['HOME'],WAYLAND_DISPLAY='wayland-7',QT_SCALE_FACTOR='1.5',TOKEN='private')
h.manager=lambda:dict(WAYLAND_DISPLAY='wayland-7')
h.missing_environment=lambda:[]
assert h.inspect('environment')=={'QT_SCALE_FACTOR':'1.5'}
os.environ['QT_SCALE_FACTOR']='bad'
assert not h.inspect('environment')
"""],env=self.env,check=True)

    def test_nested_desktop_id(self):
        folder=self.apps/'vendor'
        folder.mkdir()
        (self.apps/'probe.desktop').rename(folder/'probe.desktop')
        self.assertEqual(self.worker('fix','mime')['status']['mime'],'fixed')
        self.assertIn(b'vendor-probe.desktop',self.cache.read_bytes())
        self.assertEqual(self.worker('check')['status']['mime'],'ok')
        (folder/'loop').symlink_to(self.apps)
        self.assertEqual(self.worker('fix','mime')['status']['mime'],'failed')
        self.assertIn(b'vendor-probe.desktop',self.cache.read_bytes())

    def test_interrupted_undo_survives_expiry(self):
        self.worker('fix','mime')
        path=self.state/'self-healing.json'
        journal=json.loads(path.read_text())
        journal['history'][0].update(state='undoing',stamp=1)
        path.write_text(json.dumps(journal))
        self.assertTrue(self.worker('status')['history'])
        self.assertEqual(self.worker('wake')['events'][0]['state'],'undone')
        self.assertEqual(self.cache.read_bytes(),b'broken-private')
