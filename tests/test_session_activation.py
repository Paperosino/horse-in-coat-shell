"""Session entry point imports environment before starting all core services."""
import json,os,subprocess,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class SessionActivation(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup);self.base=Path(self.temp.name);bin=self.base/'bin';bin.mkdir();self.log=self.base/'calls'
  (self.base/'shell/assets').mkdir(parents=True);(self.base/'shell/assets/migrate_branding.py').touch()
  tool='''#!/usr/bin/python3
import os,json,sys
assert os.environ.get('XDG_CURRENT_DESKTOP') == 'HICS:Hyprland' or sys.argv[-1] == 'stop'
from pathlib import Path
with open(os.environ['HICS_SESSION_TEST_LOG'],'a') as out:out.write(json.dumps([Path(sys.argv[0]).name,*sys.argv[1:]])+'\\n')
'''
  for name in ('systemctl','dbus-update-activation-environment','python3','hyprctl'):
   file=bin/name;file.write_text(tool);file.chmod(0o755)
  self.env=dict(os.environ,PATH=str(bin)+':'+os.environ['PATH'],HICS_SESSION_TEST_LOG=str(self.log),HICS_DATA_DIR=str(self.base),XDG_CONFIG_HOME=str(self.base/'config'),XDG_STATE_HOME=str(self.base/'state'),HYPRLAND_INSTANCE_SIGNATURE='fixture',WAYLAND_DISPLAY='wayland-fixture',XDG_CURRENT_DESKTOP='Hyprland')
 def run_entry(self,action):
  result=subprocess.run(['bash',str(ROOT/'distribution/bin/hics-session'),action],env=self.env,text=True,capture_output=True,timeout=5)
  calls=[json.loads(row) for row in self.log.read_text().splitlines()] if self.log.exists() else []
  return result,calls
 def test_start_imports_environment_and_activates_core_helpers_before_shell(self):
  result,calls=self.run_entry('start');self.assertEqual(result.returncode,0,result.stderr)
  imported=next(i for i,c in enumerate(calls) if c[:3]==['systemctl','--user','import-environment'])
  helpers=['systemctl','--user','start','hics-desktop.service','hics-displays.service','hics-configuration.service']
  shell=['systemctl','--user','start','hic-session.service']
  portal=next(i for i,c in enumerate(calls) if c[0]=='python3' and c[-1].endswith('/session_portal.py'))
  self.assertLess(imported,portal);self.assertLess(portal,calls.index(helpers));self.assertLess(imported,calls.index(helpers));self.assertLess(calls.index(helpers),calls.index(shell))
  self.assertIn(['systemctl','--user','enable','hic-session.service','hics-desktop.service','hics-displays.service','hics-configuration.service'],calls)
  self.assertFalse(any('hics-screen-reader.service' in call or 'mask' in call for call in calls))
 def test_shell_restart_keeps_running_display_rollback_helpers(self):
  result,calls=self.run_entry('restart');self.assertEqual(result.returncode,0,result.stderr)
  self.assertIn(['systemctl','--user','restart','hic-session.service'],calls)
  self.assertFalse(any('restart' in c and any(unit in c for unit in ('hics-displays.service','hics-configuration.service','hics-desktop.service')) for c in calls))
 def test_no_compositor_environment_does_not_start_anything(self):
  self.env.pop('WAYLAND_DISPLAY');result,calls=self.run_entry('start');self.assertNotEqual(result.returncode,0);self.assertEqual(calls,[])
 def test_recovery_reload_starts_only_missing_session(self):
  import shutil
  if not shutil.which('lua'):self.skipTest('Lua interpreter unavailable')
  path=ROOT/'shell/assets/hyprland/layouts.lua'
  source=path.read_text()
  section=source[source.index('local function file_exists(path)'):source.index('-- Only change hics-owned rules.')]
  script="""
local calls=0
local callback
hl={exec_cmd=function() calls=calls+1 end, on=function(event,fn)
  assert(event=="config.reloaded")
  callback=fn
end}
""" + section + """
if callback then callback();callback() end
print(calls)
"""
  env=dict(self.env,XDG_RUNTIME_DIR=str(self.base),HYPRSTACK_NESTED='0')
  def count():
   return subprocess.check_output(['lua','-'],text=True,input=script,env=env,timeout=4).strip()
  self.assertEqual(count(),'0')
  directory=self.base/'hypr/fixture';directory.mkdir(parents=True)
  (directory/'recoverycfg.lua').touch()
  self.assertEqual(count(),'1')
  env['HYPRSTACK_NESTED']='1'
  self.assertEqual(count(),'0')
  env['HYPRSTACK_NESTED']='0'
  (self.base/'hics-session-fixture').touch()
  self.assertEqual(count(),'0')
 def test_session_handoff_skips_nested_compositors(self):
  import socket,sys
  from unittest.mock import patch
  with patch.object(sys,'path',[str(ROOT/'shell/assets'),*sys.path]),patch.dict(os.environ,XDG_RUNTIME_DIR=str(self.base),HYPRLAND_INSTANCE_SIGNATURE='fixture'):
   import session_runner
   directory=self.base/'hypr/fixture';directory.mkdir(parents=True)
   marker=self.base/'hics-compositor.json'
   with socket.socket(socket.AF_UNIX) as sock:
    sock.bind(str(directory/'.socket2.sock'))
    os.environ['HYPRSTACK_NESTED']='1'
    session_runner.publish_compositor()
    self.assertFalse(marker.exists())
    os.environ.pop('HYPRSTACK_NESTED')
    session_runner.publish_compositor()
    self.assertEqual(json.loads(marker.read_text()),{'signature':'fixture'})
