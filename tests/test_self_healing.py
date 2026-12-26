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

    def fake_service(self, result='exit-code', enabled='enabled'):
        self.unit='wireplumber.service'
        self.trace=self.root/'calls'
        stub=self.root/'systemctl'
        stub.write_text("""#!/bin/sh
echo "$*" >> "$HOME/calls"
case "$2" in
list-units) echo 'wireplumber.service loaded failed failed test';;
show)
    if test -f "$HOME/up"; then echo ActiveState=active; else echo ActiveState=failed; fi
    echo LoadState=loaded
    echo NeedDaemonReload=no
    echo UnitFileState="""+enabled+"""
    echo Result="""+result+"""
    ;;
start) touch "$HOME/up";;
esac
""")
        stub.chmod(0o700)

    def test_service_opt_in_verify_and_cooldown(self):
        self.fake_service()
        self.assertEqual(self.worker('check')['status'][self.unit],'found')
        self.worker('failures')
        self.assertNotIn('--user start ',self.trace.read_text())
        self.worker('set',self.unit,'on')
        row=self.worker('failures')['events'][0]
        self.assertEqual(row['state'],'fixed')
        self.assertFalse(row['undoable'])
        (self.root/'up').unlink()
        self.worker('failures')
        self.assertEqual(self.trace.read_text().count('--user start '),1)

    def test_limit_requires_explicit_resume(self):
        self.fake_service('start-limit-hit')
        self.worker('set',self.unit,'on')
        for args in [('wake',),('fix',self.unit)]:
            self.assertEqual(self.worker(*args)['status'][self.unit],'resume')
        self.assertNotIn('reset-failed',self.trace.read_text())
        self.assertEqual(self.worker('resume',self.unit)['status'][self.unit],'fixed')
        self.assertIn('--user reset-failed wireplumber.service',self.trace.read_text())

    def test_disabled_unit_and_foreign_name(self):
        self.fake_service(enabled='disabled')
        self.assertEqual(self.worker('fix',self.unit)['status'][self.unit],'blocked')
        self.assertIn('error',self.worker('fix','other.service'))
        self.assertNotIn('--user start ',self.trace.read_text())

    def test_service_already_recovered(self):
        self.fake_service()
        (self.root/'up').touch()
        self.assertEqual(self.worker('fix',self.unit)['status'][self.unit],'ok')
        self.assertNotIn('--user start ',self.trace.read_text())

    def test_explicit_mime_fallback_and_undo(self):
        self.config.mkdir()
        path=self.config/'mimeapps.list'
        before=b'# personal\n[Default Applications]\ntext/plain=gone.desktop;probe.desktop;\nimage/png=gone.desktop;probe.desktop;\n'
        path.write_bytes(before)
        self.assertEqual(self.worker('check')['status']['associations'],'found')
        self.assertEqual(path.read_bytes(),before)
        result=self.worker('fix','associations')
        self.assertEqual(path.read_bytes(),before.replace(b'gone.desktop;probe.desktop',b'probe.desktop;gone.desktop',1))
        self.worker('undo',result['events'][0]['id'])
        self.assertEqual(path.read_bytes(),before)
        (self.apps/'gone.desktop').write_text('[Desktop Entry]\nHidden=true\n')
        self.assertEqual(self.worker('check')['status']['associations'],'ok')

    def test_links_opt_in_and_no_identifiers_in_journal(self):
        subprocess.run([sys.executable,'-c',"""import self_healing as h, healing_links as links
from unittest.mock import Mock
links.plan=Mock(return_value=True)
links.apply=Mock(return_value='fixed')
context={'bluetooth':['00:11:22:33:44:55'],'network':{'uuid':'private-id'}}
h.process('links',context=context)
h.process('lookup')
links.plan.assert_not_called()
for rule in ('network','bluetooth','dns'):
    h.process('set',rule,'on')
assert len(h.process('links',context=context)['events'])==2
assert len(h.process('lookup')['events'])==1
assert not h.process('links',context=context)['events']
assert not h.process('lookup')['events']
assert links.apply.call_count==3
links.apply.return_value='empty'
assert not h.process('fix','dns')['events']
assert h.process('status')['status']['dns']=='empty'
assert not h.process('lookup')['events']
assert links.apply.call_count==4
start=h.time.time()
h.time.time=lambda:start+95
links.plan.return_value=None
assert not h.process('links',context=context)['events']
links.plan.return_value=True
links.apply.return_value='ok'
previous=h.process('status')['history']
result=h.process('links',context=context)
assert not result['events'] and result['history']==previous
links.apply.return_value='changed'
assert len(h.process('links',context=context)['events'])==2
links.apply.return_value='failed'
assert len(h.process('links',context=context)['events'])==2
h.time.time=lambda:start+200
assert not h.process('links',context=context)['events']
assert not h.process('lookup')['events']
assert 'private-id' not in h.LOG.read_text() and '00:11' not in h.LOG.read_text()
"""],env=self.env,check=True)

    def test_trial_after_crash_is_scoped_and_rate_limited(self):
        subprocess.run([sys.executable,'-c',"""import shell_recovery as r, healing_startup as h
from application_environment import application_environment
r.begin(10)
r.finish(-11,11)
assert not r.begin(12)
record=r.read(r.RECORD)
assert not h.prepare(False,record)
h.healing_policy.set_rule('startup',True)
trial=h.prepare(False,record)
assert trial['QML_DISABLE_DISK_CACHE']==trial['QSG_RHI_DISABLE_DISK_CACHE']=='1'
assert not application_environment(trial)
h.complete(trial['HICS_CACHE_TRIAL'],'ready')
h.complete(trial['HICS_CACHE_TRIAL'],'interrupted')
assert h.receipt()['state']=='incomplete'
h.complete(trial['HICS_CACHE_TRIAL'],'stable')
assert h.receipt()['state']=='incomplete'
assert not h.prepare(False,record)
r.finish(-11,13)
assert r.begin(14)
assert not h.prepare(True,r.read(r.RECORD))
"""],env=self.env,check=True)

    def test_one_shot_trial_and_user_environment(self):
        subprocess.run([sys.executable,'-c',"""import os, healing_startup as h
from application_environment import application_environment
os.environ['QML_DISABLE_DISK_CACHE']='0'
h.request(True)
assert not h.prepare(True,{}) and h.REQUEST.exists()
trial=h.prepare(False,{})
assert 'QML_DISABLE_DISK_CACHE' not in trial
assert application_environment(dict(trial,QML_DISABLE_DISK_CACHE='0'))=={'QML_DISABLE_DISK_CACHE':'0'}
assert not h.REQUEST.exists()
assert not h.prepare(False,{})
assert h.receipt()['state']=='interrupted'
"""],env=self.env,check=True)

    def test_schedule_cancel_and_report_once(self):
        self.assertTrue(self.worker('trial','on')['trialPending'])
        self.assertFalse(self.worker('trial','off')['trialPending'])
        self.worker('trial','on')
        subprocess.run([sys.executable,'-c',"""import healing_startup as h
token=h.prepare(False,{})['HICS_CACHE_TRIAL']
h.complete(token,'ready')
"""],env=self.env,check=True)
        result=self.worker('trial-status')
        self.assertFalse(result['trialPending'])
        self.assertEqual(result['events'][0]['state'],'ready')
        self.assertFalse(self.worker('trial-status')['events'])
        self.assertEqual(len(self.worker('status')['history']),1)

    def test_respect_explicit_caches(self):
        self.worker('trial','on')
        subprocess.run([sys.executable,'-c',"""import healing_startup as h
assert h.prepare(False,{})=={}
"""],env=dict(self.env,QML_FORCE_DISK_CACHE='1',QSG_RHI_PIPELINE_CACHE_LOAD='/user/cache'),check=True)
        result=self.worker('trial-status')
        self.assertFalse(result['trialPending'])
        self.assertEqual(result['status']['startup'],'explicit')

    def test_missing_exit_is_not_reported_as_a_signal(self):
        subprocess.run([sys.executable,'-c',"""import shell_recovery as r,os
r.begin(10)
r.begin(11)
os.environ['HYPRLAND_INSTANCE_SIGNATURE']='new'
r.begin(12)
r.finish(0,13)
r.begin(14)
"""],env=self.env,check=True)
        rows=self.worker('status')['crashes']
        self.assertEqual(len(rows),1)
        self.assertEqual(rows[0]['phase'],'unfinished')
        self.assertIsNone(rows[0]['code'])
        self.assertIsNone(rows[0]['seconds'])

    def test_invalid_trial_state_does_not_change_launch_or_block_ui(self):
        subprocess.run([sys.executable,'-c',"""import os, healing_startup as h
for path in (h.REQUEST,h.RESULT):
    os.mkfifo(path)
assert not h.pending() and not h.receipts()
h.RESULT.unlink()
h.REQUEST.unlink()
h.REQUEST.write_text('{"once":true,"scope":[]}')
h.RESULT.write_text('{"state":"ready","id":"broken","stamp":[]}')
assert not h.prepare(False,{})
assert not h.pending() and not h.receipts()
h.RESULT.write_text('['*2000+']'*2000)
assert not h.receipts()
h.request(True,'graphics')
assert h.mode(h.prepare(False,{}))=='graphics'
"""],env=self.env,check=True,timeout=5)
        self.assertEqual(self.worker('status')['status']['startup'],'trial')

    def test_trials_survive_restarts_without_a_running_ui(self):
        subprocess.run([sys.executable,'-c',"""import healing_startup as h
for n in range(14):
    h.request(True,'qml')
    token=h.prepare(False,{})['HICS_CACHE_TRIAL']
    h.complete(token,'ready')
h.request(True,'graphics')
h.complete(h.prepare(False,{})['HICS_CACHE_TRIAL'],'crashed')
assert len(h.receipts())==12
"""],env=self.env,check=True)
        result=self.worker('trial-status')
        self.assertEqual(len(result['events']),1)
        self.assertEqual(result['history'][0]['state'],'crashed')
        self.assertEqual(len(result['history']),12)
        self.assertTrue(all(r['state']=='incomplete' for r in result['history'][1:]))
        self.assertEqual(result['history'],self.worker('status')['history'])

    def test_scoped_trial_recurrence_and_followup(self):
        for scope in ('graphics','qml'):
            self.assertEqual(self.worker('trial','on',scope)['trialScope'],scope)
            subprocess.run([sys.executable,'-c',"""import healing_startup as h,sys
env=h.prepare(False,{})
assert h.mode(env)==sys.argv[1]
assert len(env)==3
h.complete(env['HICS_CACHE_TRIAL'],'ready')
""",scope],env=self.env,check=True)
            result=self.worker('trial-status')
            self.assertEqual(result['events'][0]['scope'],scope)
            final='crashed' if scope=='graphics' else 'stable'
            subprocess.run([sys.executable,'-c',"""import healing_startup as h,sys
h.complete(h.receipt()['id'],sys.argv[1])
""",final],env=self.env,check=True)
            self.assertEqual(self.worker('trial-status')['events'][0]['state'],final)
            self.assertFalse(self.worker('trial-status')['events'])
        self.assertEqual(len(self.worker('status')['history']),2)

    def test_crash_groups_and_bounds(self):
        subprocess.run([sys.executable,'-c',"""import shell_recovery as r
for n in range(14):
    r.begin(n*180)
    r.finish(-11 if n<13 else -6,n*180+10,phase='ready',mode='qml')
r.begin(3000)
r.finish(0,3005)
"""],env=self.env,check=True)
        crashes=self.worker('status')['crashes']
        self.assertEqual(len(crashes),12)
        self.assertEqual(crashes[0]['cause'],'SIGABRT')
        self.assertEqual(crashes[1]['repeats'],11)
        self.assertEqual(crashes[1]['seconds'],10)
