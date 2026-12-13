#!/usr/bin/env python3
"""Verify capture privacy for a magenta Qt client on Hyprland 0.57.2 in a nested session.

Usage: integration_cast_privacy.py /path/to/extracted/root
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
  with (b/'compositor.log').open('w') as log:comp=subprocess.Popen(['Hyprland','--config',str(entry)],env=env,stdout=log,stderr=subprocess.STDOUT);processes.append(comp)
  for _ in range(120):
   if comp.poll() is not None:raise RuntimeError('compositor exited')
   inst=next((x for x in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if x['pid']==comp.pid),None)
   if inst:break
   time.sleep(.1)
  else:raise RuntimeError('no compositor')
  env.update(WAYLAND_DISPLAY=inst['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=inst['instance'])
  def ctl(*args):
   return subprocess.check_output(["hyprctl","-i",inst["instance"],*args],env=env,text=True,timeout=8).strip()
  def cast(*args):
   out=subprocess.run(["python3",data/"shell/assets/cast_privacy.py",*args],capture_output=True,text=True,env=env,timeout=12)
   print("CAST",out.stdout,out.stderr,flush=True)
   assert out.returncode==0
   return json.loads(out.stdout)
  assert not ctl("configerrors")
  win=subprocess.Popen(["python3","-c", """from PySide6.QtWidgets import QApplication,QWidget
app=QApplication([])
app.setDesktopFileName('org.test.hics')
w=QWidget()
w.resize(400,270)
w.setStyleSheet('background: #ff00ff')
w.show()
app.exec()"""],env=env)
  processes.append(win)
  from PIL import Image
  import io
  def count():
   image=Image.open(io.BytesIO(subprocess.check_output(["grim","-"],env=env,timeout=4))).convert("RGB")
   return sum(n for n,(r,g,blue) in image.getcolors(4000000) if r>220 and blue>220 and g<45)
  def check(visible):
   for i in range(30):
    n=count()
    if (n>10000 if visible else n==0):
     print("PIXELS",n,flush=True)
     return
    time.sleep(.1)
   raise RuntimeError("unexpected visibility "+str(n))
  check(True)
  cast("status")
  cast("app","add","org.test.hics")
  check(False)
  cast("show","org.test.hics")
  check(True)
  ctl("reload")
  check(False)
  assert cast("status")["shown"]==""
  cast("show","org.test.hics")
  check(True)
  cast("show","org.test.hics")
  check(False)
  cast("off")
  check(True)
 finally:
  for p in reversed(processes):
   if p.poll() is None:p.terminate()
  for p in reversed(processes):
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:p.kill();p.wait()
