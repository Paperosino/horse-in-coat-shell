"""Panel persistence, recovery boundaries and real isolated worker capabilities."""
import importlib,json,os,subprocess,sys,tempfile,unittest
from pathlib import Path
from unittest.mock import patch
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'shell/assets'))
class DesktopCompletion(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup);self.base=Path(self.temp.name)
  self.env=patch.dict(os.environ,{f'XDG_{key}_HOME':str(self.base/key.lower()) for key in ('CONFIG','STATE','DATA')});self.env.start();self.addCleanup(self.env.stop)
  for name in ('feature_common','panel_manager','plugin_manager','extension_recovery','isolated_extension'):
   module=importlib.import_module(name);setattr(self,name,importlib.reload(module))
 def test_manifest_style_policy(self):
  manifest=self.base/'manifest.json'
  data=dict(id="demo",name="Demo",barWidget="Bar.qml")
  manifest.write_text(json.dumps(data))
  bar=self.base/'Bar.qml'
  bar.write_text('Item { /* width:12; */ width: parent.width; property string note: "radius: 12;" }')
  self.assertTrue(self.plugin_manager.manifest(self.base)['compatible'])
  for style in ('color: "red"', 'font.family: "Test"', 'width: 42'):
   bar.write_text('Item { '+style+' }')
   result=self.plugin_manager.manifest(self.base)
   self.assertFalse(result['compatible'])
   self.assertEqual(result['styleIssues'],['barWidget'])
  manifest.write_text(json.dumps(dict(data,api='hics-1')))
  self.assertTrue(self.plugin_manager.manifest(self.base)['compatible'])
 def test_independent_panel_layers_and_undo(self):
  manager=self.panel_manager
  state=manager.apply('add',payload={'screen':'TEST-1'});first=state['panels'][0]
  state=manager.apply('add',payload={'screen':'TEST-1'});second=state['panels'][1]
  path=manager.layer(first);config=json.loads(path.read_text());config['bar']['entries']=[{'id':'clock','enabled':True}];path.write_text(json.dumps(config))
  manager.apply('update',first['id'],{'edge':'top','autoHide':True})
  self.assertEqual(json.loads(path.read_text())['bar']['entries'],[{'id':'clock','enabled':True}]);self.assertFalse(json.loads(path.read_text())['bar']['persistent'])
  self.assertTrue(json.loads(manager.layer(second).read_text())['bar']['persistent'])
  manager.apply('remove',first['id']);restored=manager.apply('restore',first['id']);self.assertEqual(len(restored['panels']),2)
  before=manager.PATH.read_bytes()
  with self.assertRaises(ValueError):manager.apply('update',first['id'],{'thickness':10000})
  self.assertEqual(manager.PATH.read_bytes(),before)
 def test_clean_restart_and_crash_recovery(self):
  recovery=self.extension_recovery;recovery.begin();recovery.finish(0);recovery.begin()
  self.assertFalse(self.feature_common.read_json(recovery.CONFIG/'plugins.json').get('recoveryMode',False))
  recovery.finish(-11);recovery.begin();prefs=self.feature_common.read_json(recovery.CONFIG/'plugins.json')
  self.assertTrue(prefs['recoveryMode']);self.assertEqual(prefs['recoveryAllow'],{})
 def test_extension_marker_fifo_never_blocks_and_disables_extensions(self):
  r=self.extension_recovery;r.MARKER.parent.mkdir(parents=True);os.mkfifo(r.MARKER)
  r.begin()
  self.assertTrue(self.feature_common.read_json(r.CONFIG/'plugins.json')['recoveryMode'])
  self.assertTrue(r.MARKER.is_file());r.finish(0)
 def test_extension_marker_symlink_never_reads_or_modifies_target(self):
  r=self.extension_recovery;r.MARKER.parent.mkdir(parents=True)
  external=self.base/'external';external.write_text('{"clean":true}')
  r.MARKER.symlink_to(external);r.begin()
  self.assertTrue(self.feature_common.read_json(r.CONFIG/'plugins.json')['recoveryMode'])
  self.assertEqual(external.read_text(),'{"clean":true}');self.assertFalse(r.MARKER.is_symlink())
 def test_extension_marker_oversize_fails_closed(self):
  r=self.extension_recovery;r.MARKER.parent.mkdir(parents=True)
  with r.MARKER.open('wb') as stream:stream.truncate(16*1024*1024)
  r.begin();self.assertTrue(self.feature_common.read_json(r.CONFIG/'plugins.json')['recoveryMode'])
 def test_extension_marker_invalid_schema_fails_closed(self):
  r=self.extension_recovery
  for record in ({'clean':'false','boot':'x'},{'clean':True,'boot':[]},{'clean':False,'boot':'x','exitCode':{}}):
   with self.subTest(record=record):
    self.feature_common.atomic_json(r.MARKER,record)
    r.begin();self.assertTrue(self.feature_common.read_json(r.CONFIG/'plugins.json')['recoveryMode'])
 def test_corrupt_preferences_are_preserved_and_extensions_fail_closed(self):
  manager=self.plugin_manager;r=self.extension_recovery
  for raw in (b'{invalid',b'[]',b'{"enabled":[]}',b'{"settings":{"x":null}}',b'{"enabled":{"x":"yes"}}'):
   with self.subTest(raw=raw):
    manager.PREFS.parent.mkdir(parents=True,exist_ok=True);manager.PREFS.write_bytes(raw)
    result=manager.scan();self.assertTrue(result['recoveryMode']);self.assertTrue(result['errors'])
    self.assertFalse(any(p['enabled'] for p in result['plugins']))
    with self.assertRaisesRegex(ValueError,'file was preserved'):manager.recovery(False)
    with patch.dict(os.environ,HICS_SAFE_MODE='1'):r.begin()
    self.assertEqual(manager.PREFS.read_bytes(),raw)
 def test_preferences_fifo_and_symlink_never_authorize_writes(self):
  manager=self.plugin_manager;manager.PREFS.parent.mkdir(parents=True)
  os.mkfifo(manager.PREFS)
  self.assertTrue(manager.scan()['recoveryMode'])
  with self.assertRaises(ValueError):manager.recovery(True)
  self.assertTrue(__import__('stat').S_ISFIFO(manager.PREFS.lstat().st_mode))
  manager.PREFS.unlink();external=self.base/'external';external.write_text('{"enabled":{}}')
  manager.PREFS.symlink_to(external)
  self.assertTrue(manager.scan()['recoveryMode'])
  with self.assertRaises(ValueError):manager.recovery(True)
  self.assertEqual(external.read_text(),'{"enabled":{}}');self.assertTrue(manager.PREFS.is_symlink())
 def test_real_plugin_cli_rejects_oversize_without_overwriting(self):
  manager=self.plugin_manager;manager.PREFS.parent.mkdir(parents=True)
  with manager.PREFS.open('wb') as stream:stream.truncate(16*1024*1024)
  result=subprocess.run([sys.executable,str(ROOT/'shell/assets/plugin_manager.py'),'recovery','off'],text=True,capture_output=True,timeout=5)
  self.assertEqual(result.returncode,1);self.assertIn('file was preserved',json.loads(result.stdout)['error'])
  self.assertEqual(manager.PREFS.stat().st_size,16*1024*1024)
 def test_malformed_manifest_does_not_break_catalogue(self):
  m=self.plugin_manager;m.USER.mkdir(parents=True)
  for index,fields in enumerate(({'metadata':None},{'entryPoints':[]},{'settingsSchema':{}},{'dependencies':None})):
   folder=m.USER/('bad-'+str(index));folder.mkdir()
   (folder/'manifest.json').write_text(json.dumps({'id':folder.name,'api':'hics-1',**fields}))
  state=m.scan();self.assertEqual(len(state['errors']),4)
  self.assertTrue(any(p['id']=='pomodoro' for p in state['plugins']))
  self.assertFalse(any(p['id'] in ('quick-actions','night-light','ui-sounds') for p in state['plugins']))
 def test_nonregular_manifest_rejected_without_following_links(self):
  m=self.plugin_manager;folder=self.base/'bad-plugin';folder.mkdir();path=folder/'manifest.json'
  os.mkfifo(path)
  with self.assertRaises(ValueError):m.manifest(folder)
  path.unlink();outside=self.base/'outside';outside.write_text('{"id":"external","api":"hics-1"}')
  path.symlink_to(outside)
  with self.assertRaises(ValueError):m.manifest(folder)
  self.assertEqual(json.loads(outside.read_text())['id'],'external')
 def test_invalid_manifest_json_is_not_treated_as_legacy_plugin(self):
  m=self.plugin_manager;folder=self.base/'invalid';folder.mkdir();(folder/'manifest.json').write_text('{invalid')
  with self.assertRaises(ValueError):m.manifest(folder)
 def test_deep_manifest_does_not_abort_catalogue(self):
  m=self.plugin_manager;m.USER.mkdir(parents=True);folder=m.USER/'deep';folder.mkdir()
  (folder/'manifest.json').write_text('{"nested":'+'['*2000+'0'+']'*2000+'}')
  state=m.scan();self.assertEqual(len(state['errors']),1)
  self.assertIn('nesting limit',state['errors'][0]);self.assertTrue(state['plugins'])
 def test_qml_scanner_rejects_fifo_and_oversize_sources(self):
  m=self.plugin_manager;folder=self.base/'sources';folder.mkdir();path=folder/'Bad.qml'
  (folder/'manifest.json').write_text('{"id":"sources","main":"Bad.qml"}')
  os.mkfifo(path)
  with self.assertRaises(ValueError):m.manifest(folder)
  path.unlink()
  with path.open('wb') as stream:stream.truncate(3*1024*1024)
  with self.assertRaises(ValueError):m.manifest(folder)
 def test_qml_scanner_bounds_tree_and_rejects_links(self):
  m=self.plugin_manager;folder=self.base/'tree';folder.mkdir();target=folder/'link.qml'
  target.symlink_to(self.base/'missing')
  with self.assertRaisesRegex(ValueError,'symlink'):list(m.qml_files(folder))
  target.unlink();nested=folder
  for _ in range(34):nested=nested/'d';nested.mkdir()
  with self.assertRaisesRegex(ValueError,'too deep'):list(m.qml_files(folder))
 def test_qml_source_reused_between_entrypoints_and_compatibility_scan(self):
  m=self.plugin_manager;folder=self.base/'reuse';folder.mkdir();path=folder/'Main.qml';path.write_text('import QtQuick\nItem {property var pluginApi}')
  (folder/'manifest.json').write_text('{"id":"reuse","entryPoints":{"main":"Main.qml","barWidget":"Main.qml"}}')
  with patch.object(m,'bounded_text',wraps=m.bounded_text) as read:
   result=m.manifest(folder)
  self.assertTrue(result['compatible']);self.assertEqual(sum(call.args[0]==path for call in read.call_args_list),1)
 def test_qml_scanner_bounds_entry_count_even_without_qml(self):
  import contextlib,types
  m=self.plugin_manager;entry=types.SimpleNamespace(name='file.bin',is_symlink=lambda:False,is_dir=lambda **kwargs:False)
  @contextlib.contextmanager
  def many(_):yield (entry for _ in range(5000))
  with patch.object(m.os,'scandir',side_effect=many):
   with self.assertRaisesRegex(ValueError,'4096 entries'):list(m.qml_files(self.base))
 def test_qml_scanner_caps_combined_source_bytes(self):
  m=self.plugin_manager;folder=self.base/'large-tree';folder.mkdir()
  (folder/'manifest.json').write_text('{"id":"large-tree"}')
  for index in range(9):(folder/(str(index)+'.qml')).write_bytes(b' '*(2*1024*1024))
  with self.assertRaisesRegex(ValueError,'16 MiB'):m.manifest(folder)
 def test_widget_placement_does_not_replace_settings(self):
  manager=self.plugin_manager;manager.atomic_json(manager.PREFS,{'settings':{'system-monitor':{'refresh':5}}})
  manager.desktop_layout('system-monitor',{'screen':'TEST-1','geometry':{'x':48,'y':64,'locked':True}})
  manager.desktop_layout('system-monitor',{'screen':'TEST-2','geometry':{'x':128,'width':320}})
  prefs=manager.read_json(manager.PREFS);self.assertEqual(prefs['settings']['system-monitor']['refresh'],5)
  self.assertEqual(prefs['desktopLayout']['system-monitor']['TEST-1']['x'],48)
  self.assertEqual(prefs['desktopLayout']['system-monitor']['TEST-2']['x'],128)
  with self.assertRaises(ValueError):manager.desktop_layout('system-monitor',{'screen':'TEST-1','geometry':{'x':float('nan')}})
 def test_real_sandbox_denies_home_bus_and_network(self):
  worker=self.base/'worker.py';secret=self.base/'secret';secret.write_text('host-only')
  worker.write_text('''import json,os,socket
from pathlib import Path
assert not Path(%r).exists()
assert not os.environ.get('DBUS_SESSION_BUS_ADDRESS')
try:
 socket.create_connection(('1.1.1.1',53),timeout=.2)
 raise AssertionError('network escaped')
except OSError:pass
Path('/data/counter').write_text('private')
print(json.dumps({'slots':{'desktopWidget':[{'type':'label','text':'sandbox passed'}]}}))
'''%str(secret))
  command=self.isolated_extension.sandbox_command({'path':str(self.base),'worker':str(worker),'id':'fixture','networkRequested':False})
  # The plugin itself is readable, so use a separate host path as secret.
  with tempfile.NamedTemporaryFile(prefix='hics-host-secret-') as outside:
   worker.write_text(worker.read_text().replace(str(secret),outside.name))
   result=subprocess.run(command,capture_output=True,text=True,timeout=10)
  self.assertEqual(result.returncode,0,result.stderr);self.assertEqual(json.loads(result.stdout)['slots']['desktopWidget'][0]['text'],'sandbox passed')
  self.assertEqual((self.feature_common.STATE/'plugins/fixture/counter').read_text(),'private')
 def test_declarative_protocol_rejects_executable_properties(self):
  validate=self.isolated_extension.validate_state
  for row in ({'type':'label','text':'x','onClicked':'exec()'},{'type':'progress','value':float('nan')},{'type':'toggle','value':'true'}):
   with self.assertRaises(ValueError):validate({'slots':{'desktopWidget':[row]}})
if __name__=='__main__':unittest.main()
