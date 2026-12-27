#!/usr/bin/env python3
"""Run an extracted hics package on Hyprland 0.57.2 in a nested session.

Usage: integration_packaged_session_057.py /path/to/extracted/root
Use matching Hyprland executables and libraries on PATH/LD_LIBRARY_PATH.
The session and system buses, user files and audio are isolated.
"""
import json,os,subprocess,tempfile,time,sys
from pathlib import Path
if len(sys.argv)!=2:raise SystemExit(__doc__)
root=Path(sys.argv[1]).resolve(strict=True);data=root/'usr/share/hics'
sys.path.insert(0,str(data/'shell/assets'))
import session_bootstrap
with tempfile.TemporaryDirectory(prefix='hics-packaged-session-') as name:
 b=Path(name);(b/'home').mkdir(); config=b/'config'; variables,entry=session_bootstrap.prepare(data,config)
 env=dict(os.environ,**variables,HOME=str(b/'home'),AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(config),XDG_DATA_HOME=str(b/'data'),XDG_STATE_HOME=str(b/'state'),XDG_CACHE_HOME=str(b/'cache'),HYPRSTACK_NESTED='1',HICS_NO_ONBOARDING='1',HICS_CONFIG_NO_SYSTEMD='1',HICS_DISPLAY_NO_SYSTEMD='1',DBUS_SYSTEM_BUS_ADDRESS='unix:path='+str(b/'absent-system'),PULSE_SERVER='unix:'+str(b/'absent-pulse'),PIPEWIRE_REMOTE='hics-fixture-absent',HICS_HELPER_DIR=str(root/'usr/bin'),HICS_SHELL_DIR=str(data/'shell'),HYPRSTACK_SHELL_DIR=str(data/'shell'),HICS_LIB_DIR=str(data/'lib'),QT_QPA_PLATFORM='wayland')
 env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
 processes=[]
 try:
  busconfig=b/'bus.conf';busconfig.write_text('<busconfig><type>session</type><listen>unix:path='+str(b/'bus')+'</listen><auth>EXTERNAL</auth><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
  bus=subprocess.Popen(['dbus-daemon','--nofork','--print-address=1','--config-file='+str(busconfig)],stdout=subprocess.PIPE,text=True);processes.append(bus);env['DBUS_SESSION_BUS_ADDRESS']=bus.stdout.readline().strip()
  source=b/'style.conf'
  source.write_text("decoration {\n rounding = 17\n}\nexec-once = ignored\n")
  def import_settings(*args):
   return json.loads(subprocess.check_output([str(root/'usr/bin/hics'),'import-hyprland',*args],
     env=dict(env,HICS_DATA_DIR=str(data)),text=True,timeout=10))
  local=config/'hics/local.lua'
  original=local.read_bytes() if local.exists() else None
  plan=import_settings(source)
  assert plan['settings']=={'decoration.rounding':17} and plan['skippedLines']==[4],plan
  import_settings(source,'--apply',plan['token'])
  with (b/'compositor.log').open('w') as log:comp=subprocess.Popen(['Hyprland','--config',str(entry)],env=env,stdout=log,stderr=subprocess.STDOUT);processes.append(comp)
  for _ in range(120):
   if comp.poll() is not None:raise RuntimeError('compositor exited')
   inst=next((x for x in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if x['pid']==comp.pid),None)
   if inst:break
   time.sleep(.1)
  else:raise RuntimeError('no compositor')
  env.update(WAYLAND_DISPLAY=inst['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=inst['instance'])
  with (b/'shell.log').open('w') as log:shell=subprocess.Popen([str(root/'usr/bin/hics-shell')],env=env,stdout=log,stderr=subprocess.STDOUT);processes.append(shell)
  qs=data/'qs/bin/hics-qs';qenv=dict(env,LD_LIBRARY_PATH=str(data/'qs/lib')+':'+env.get('LD_LIBRARY_PATH',''))
  for _ in range(160):
   if shell.poll() is not None:raise RuntimeError('shell exited '+str(shell.returncode))
   r=subprocess.run([str(qs),'ipc','-p',str(data/'shell'),'call','sessionHealth','ready'],env=qenv,capture_output=True,text=True)
   if r.stdout.strip()=='true':break
   time.sleep(.1)
  else:raise RuntimeError('shell not ready')
  print('READY',flush=True)
  sample=json.loads(subprocess.check_output([sys.executable,Path(__file__).with_name('perf_baseline.py'),
      '--pid',str(shell.pid),'--seconds','1','--frames','--startup','--surfaces'],
      env=dict(qenv,HICS_TEST_DATA=str(data)),text=True,timeout=15))
  assert sample['frameIntervalMs']>=950 and sample['submittedFrames']>=0 and sample['shellObserverToFirstFrameMs']>=0,sample
  assert all(x['total']>=x['visible']>0 for x in sample['quickWindows']),sample
  print('PASS: on-demand frames, shell startup and window counts',flush=True)
  def preset(*args):
   return subprocess.check_output([str(qs),'ipc','-p',str(data/'shell'),'call','barPreset',*args],env=qenv,text=True,timeout=10).strip()
  assert preset('select','unknown')!='ok'
  for name in ('islands','pill','notch','island-top-center','full'):
   assert preset('select',name)=='ok',name
  assert preset('showWidget','unknown','true')=='unknown widget'
  print('PASS: main panel preset IPC',flush=True)
  def center(method):
   return subprocess.check_output([str(qs),'ipc','-p',str(data/'shell'),'call','drawers',method,'controlCenter'],env=qenv,text=True,timeout=10).strip()
  center('toggle')
  assert center('isOpen')=='1'
  binds=json.loads(subprocess.check_output(['hyprctl','-i',inst['instance'],'binds','-j'],env=env))
  retired={"Workspaces: "+action for action in (
   "Toggle special workspace","Toggle music workspace","Toggle system monitor workspace",
   "Toggle todo workspace","Move window to special workspace","Return window from special workspace")}
  assert not retired.intersection(b["description"] for b in binds)
  assert any(b['description']=='Session: Toggle control center' and b['modmask']==64
             and b['key']=='Escape' and not b['locked'] for b in binds)
  assert center('isOpen')=='1'
  center('toggle')
  assert center('isOpen')=='0'
  print('PASS: control center IPC',flush=True)
  ctl=lambda *args:subprocess.check_output(['hyprctl','-i',inst['instance'],*args],env=env,text=True,timeout=10).strip()
  errors=ctl('configerrors')
  assert errors in ('','ok'),errors
  print('CONFIG_ERRORS',repr(errors),flush=True)
  rounding=json.loads(ctl('-j','getoption','decoration:rounding'))
  assert rounding['int']==17,rounding
  undo=import_settings('--undo')
  import_settings('--undo','--apply',undo['token'])
  assert (local.read_bytes() if local.exists() else None)==original
  print('PASS: imported rounding loaded by Hyprland and original local.lua restored',flush=True)
  for key in ("mouse_move_enables_dpms","key_press_enables_dpms","allow_session_lock_restore"):
   option=json.loads(ctl('-j','getoption','misc:'+key))
   assert option['bool'] and option['set'],option
  # Exercise the same dispatcher as the lock screen, only in the private seat.
  assert ctl('repl','hl.config({input={kb_layout="us,ru"}})')=='ok'
  def layouts():
   return {k['name']:k['active_keymap'] for k in json.loads(ctl('-j','devices'))['keyboards'] if k['layout']=='us,ru'}
  before=layouts()
  assert before and ctl("switchxkblayout","all","next")=='ok'
  after=layouts()
  assert before.keys()==after.keys() and all(before[k]!=after[k] for k in before),(before,after)
  assert ctl("switchxkblayout","all","next")=='ok' and layouts()==before
  print('PASS: wake options and keyboard layout round trip')
  with (b/'sunset.log').open('w') as log:
   renderer=subprocess.Popen(['hyprsunset','--temperature','4300'],env=env,stdout=log,stderr=subprocess.STDOUT)
   processes.append(renderer)
   for _ in range(40):
    if renderer.poll() is not None:raise RuntimeError('hyprsunset stopped before applying temperature')
    reply=subprocess.run(['hyprctl','-i',inst['instance'],'hyprsunset','temperature'],env=env,
                         capture_output=True,text=True,timeout=2)
    if reply.returncode==0 and reply.stdout.strip()=='4300':break
    time.sleep(.1)
   else:raise RuntimeError('night light did not reach 4300 K')
   renderer.terminate();renderer.wait(timeout=4)
  print('PASS: real hyprsunset temperature in isolated session')
  print('PLUGINS',ctl('plugin','list'),flush=True)
  print('SHELL_PID',shell.pid,'EXE',os.readlink('/proc/'+str(shell.pid)+'/exe'),flush=True)
  for plugin in ('hics-motion.so','libspatialoverview.so'):
   assert ctl('plugin','load',str(data/'native'/plugin)) == 'ok'
  print('CANVAS',ctl('repl','return hyprstack_layouts.set_mode("canvas")'),flush=True)
  time.sleep(1)
  canvas=json.loads(ctl('spatialoverview'));print('CANVAS_STATE',json.dumps(canvas),flush=True)
  assert canvas['screens'],canvas
  for enabled in ('false','true'):
   response=json.loads(subprocess.check_output([sys.executable,data/'shell/assets/layout_controls.py','save'],
      input='{"canvasAnimate":'+enabled+'}',env=env,text=True,timeout=20))
   assert response['canvasAnimate']==(enabled=='true'),response
   value=ctl('repl','return hl.get_config("plugin.spatialoverview.animation.enabled")')
   assert value==enabled,(enabled,value)
  for reduced,expected in [('true','false'),('false','true')]:
   assert ctl('repl','hyprstack_layouts.canvas_motion('+reduced+'); return hl.get_config("plugin.spatialoverview.animation.enabled")')==expected
  print('PASS: native camera animation preference and reduced motion')
  assert subprocess.check_output([str(qs),'ipc','-p',str(data/'shell'),'call','sessionHealth','ready'],env=qenv,text=True,timeout=10).strip()=='true'
  print('CANVAS_BACK',ctl('repl','return hyprstack_layouts.set_mode("scrolling")'),flush=True)
  assert shell.poll() is None and comp.poll() is None

  assert not ctl('configerrors')
  assert Path('/proc/'+str(shell.pid)+'/exe').stat().st_ino==qs.stat().st_ino
  issues=[line for line in (b/'shell.log').read_text(errors='replace').splitlines()
          if any(name in line for name in ('ControlCenter.qml','ControlEditor.qml','Vitals.qml','HoldAction.qml','ControlLayout.qml','session/Wrapper.qml')) and ('WARN' in line or 'ERROR' in line)]
  assert not issues,issues
  print('PASS: packaged runtime session reports first frame ready',flush=True)
  if os.environ.get('HICS_TEST_PIG_STUMP'):
   # Two independent Qt toplevels in one process, matching the editor's
   # desktop file name and the reference window's initial title.
   fixture = """from PySide6.QtCore import QSocketNotifier, Qt
from PySide6.QtWidgets import QApplication, QWidget
app = QApplication([])
app.setApplicationName("pig-stump")
app.setDesktopFileName("pig-stump")
editor = QWidget()
editor.setWindowTitle("Pig Stump")
editor.resize(320, 220)
editor.show()
reference = QWidget(None, Qt.Window | Qt.FramelessWindowHint)
reference.setWindowTitle("Pig Stump — Reference")
reference.resize(180, 120)
ready = QSocketNotifier(0, QSocketNotifier.Read)
def show_reference():
    ready.setEnabled(False)
    reference.show()
ready.activated.connect(show_reference)
app.exec()
"""
   pig=subprocess.Popen([sys.executable,'-c',fixture],env=env,stdin=subprocess.PIPE)
   processes.append(pig)
   def pig_window(title):
    deadline=time.monotonic()+5
    while time.monotonic()<deadline and pig.poll() is None:
     for win in json.loads(ctl('-j','clients')):
      if win['pid']==pig.pid and win['initialTitle']==title and win['mapped']:
       assert win['class']=='pig-stump',win
       return win
     time.sleep(.05)
    raise AssertionError(f'Qt client did not map: {title}')
   editor=pig_window('Pig Stump')
   assert not editor['pinned'],editor
   ctl('repl','hl.dispatch(hl.dsp.focus({window="address:' + editor['address'] + '"}))')
   active=json.loads(ctl('-j','activewindow'))
   assert active.get('address')==editor['address'],(active,editor)
   pig.stdin.close()
   reference=pig_window('Pig Stump — Reference')
   assert reference['floating'] and reference['pinned'],reference
   assert not pig_window('Pig Stump')['pinned']
   assert json.loads(ctl('-j','activewindow')).get('address')==editor['address']
   pig.terminate()
   pig.wait(timeout=4)
   print('PASS: only the Pig Stump reference floats pinned without stealing focus',flush=True)
  if os.environ.get('HICS_TEST_PIN_ORDER'):
   from PIL import Image
   ctl('repl','return hyprstack_layouts.set_mode("stacking")')
   def launch(title,color):
    script="""import sys
from PySide6.QtWidgets import QApplication,QWidget
app=QApplication([])
app.setDesktopFileName('pig-stump')
from PySide6.QtGui import QPainter,QColor
class Test(QWidget):
  def paintEvent(self,e):
   p=QPainter(self);p.fillRect(self.rect(),QColor(sys.argv[2]));p.end()
w=Test()
w.setWindowTitle(sys.argv[1])
w.setStyleSheet('background:'+sys.argv[2])
w.resize(220,154)
w.show()
app.exec()"""
    p=subprocess.Popen([sys.executable,'-c',script,title,color],env=env)
    processes.append(p)
    for _ in range(100):
     for win in json.loads(ctl('-j','clients')):
      if win['pid']==p.pid and win['mapped']:return win['address']
     time.sleep(.04)
    raise Exception(title)
   def place(addr):
    ctl('repl','local w=hl.get_window("address:'+addr+'"); hl.dispatch(hl.dsp.window.move({window=w,x=80,y=80,relative=false}))')
   def focus(addr,expected):
    ctl('repl','hl.dispatch(hl.dsp.focus({window="address:'+addr+'"}))')
    # Check rendered stacking as well as keyboard focus. The compositor
    # can report the right active window even while another pin covers it.
    deadline=time.monotonic()+5
    while True:
     active=json.loads(ctl('-j','activewindow')).get('address')
     subprocess.run(['grim','-s','1',str(b/'grab.png')],env=env,check=True,timeout=4)
     with Image.open(b/'grab.png') as frame:
      pixel=frame.getpixel((150,150))[:3]
     if active==addr and all(abs(x-y)<20 for x,y in zip(pixel,expected)):break
     assert time.monotonic()<deadline,(addr,active,pixel,expected)
     time.sleep(.05)
   editor=launch("Pig Stump","red")
   ref=launch("Pig Stump — Reference","blue")
   for w in (editor,ref):place(w)
   for color,rgb in [('lime',(0,255,0)),('yellow',(255,255,0))]:
    video=launch("Picture-in-Picture",color)
    place(video)
    focus(video,rgb)
    focus(ref,(0,0,255))
    focus(editor,(0,0,255))
   print('PASS: selected pin stays above overlapping videos',flush=True)
  if os.environ.get('HICS_TEST_FREEZE'):
   subprocess.run([str(root/'usr/bin/hics'),'screenshot','--freeze'],
                  env=dict(env,HICS_DATA_DIR=str(data)),timeout=12,check=True)
   deadline=time.monotonic()+5
   while 'hyprstack-area-picker' not in ctl('layers'):
    assert time.monotonic()<deadline,'frozen picker did not map'
    time.sleep(.05)
   # Qt can request the frame again after mapping at the output scale.
   for _ in range(10):
    time.sleep(.1)
    assert 'hyprstack-area-picker' in ctl('layers'),'frozen picker disappeared'
   assert 'Cannot open: file://' + env['XDG_RUNTIME_DIR'] + '/hics-freeze-' not in (b/'shell.log').read_text(errors='replace')
   print('PASS: frozen screenshot remains mapped after first frame')

 except Exception:
  for log in b.glob('*.log'):print(log.name,log.read_text(errors='replace')[-8000:],flush=True)
  raise
 finally:
  for p in reversed(processes):
   if p.poll() is None:p.terminate()
  for p in reversed(processes):
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:p.kill();p.wait()
  if os.environ.get('HICS_TEST_FREEZE') and 'shell' in locals():
   for frame in Path(env['XDG_RUNTIME_DIR']).glob(f'hics-freeze-{shell.pid}-*.png'):
    frame.unlink(missing_ok=True)
