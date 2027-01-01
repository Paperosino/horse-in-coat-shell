#!/usr/bin/env python3
"""Check xdg window-geometry margins against fixed min/max content sizes.

Run with stock 0.57 Hyprland and matching libraries on PATH/LD_LIBRARY_PATH.
"""
import json,os,shlex,subprocess,tempfile,time
from pathlib import Path
with tempfile.TemporaryDirectory(prefix='hics-size057-') as name:
 root=Path(name); source=Path(__file__).resolve().parent/'fixtures/xdg-size-hints-probe.c'
 xml=Path(subprocess.check_output(['pkg-config','--variable=pkgdatadir','wayland-protocols'],text=True).strip())/'stable/xdg-shell/xdg-shell.xml'
 for command,suffix in (('client-header','h'),('private-code','c')):
  subprocess.run(['wayland-scanner',command,str(xml),str(root/('xdg-shell.'+suffix))],check=True)
 flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','wayland-client'],text=True))
 subprocess.run(['cc',str(source),str(root/'xdg-shell.c'),'-I',str(root),*flags,'-o',str(root/'probe')],check=True)
 config=root/'config.lua'; config.write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\nhl.window_rule({name="size-test",match={class="org.hics.SizeHintsProbe"},float=true})\n')
 env=dict(os.environ,AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(root/'config'),XDG_STATE_HOME=str(root/'state'),XDG_DATA_HOME=str(root/'data'),XDG_CACHE_HOME=str(root/'cache'));env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
 log=(root/'hypr.log').open('w'); processes=[]
 try:
  comp=subprocess.Popen(['Hyprland','--config',str(config)],env=env,stdout=log,stderr=subprocess.STDOUT); processes.append(comp); instance=None
  for _ in range(100):
   if comp.poll() is not None: raise RuntimeError('compositor exited')
   instance=next((x for x in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if x['pid']==comp.pid),None)
   if instance: break
   time.sleep(.1)
  assert instance
  env.update(WAYLAND_DISPLAY=instance['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=instance['instance'])
  def ctl(*args):return subprocess.check_output(['hyprctl','-i',instance['instance'],*args],env=env,text=True,timeout=10).strip()
  plugin=Path(os.environ.get('HICS_TEST_NATIVE_DIR','/usr/share/hics/native'))/'hics-window-management.so'
  assert ctl('plugin','load',str(plugin))=='ok'
  app=subprocess.Popen([str(root/'probe')],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);processes.append(app)
  for _ in range(80):
   clients=json.loads(ctl('-j','clients'));found=next((w for w in clients if w['class']=='org.hics.SizeHintsProbe'),None)
   if found:break
   time.sleep(.1)
  assert found
  addr=found['address']; ctl('repl','local w=hl.get_window("address:'+addr+'");hl.dispatch(hl.dsp.window.resize({window=w,x=250,y=150,relative=false}))')
  time.sleep(.5);found=next(w for w in json.loads(ctl('-j','clients')) if w['address']==addr)
  print('size',found['size'])
  assert found['size']==[400,240], 'window-geometry margins changed the fixed client size'
  print('PASS: xdg min/max size excludes client shadow margins')
 except Exception:
  print((root/'hypr.log').read_text(errors='replace')[-6000:]);raise
 finally:
  for p in reversed(processes):
   if p.poll() is None:p.terminate()
  for p in reversed(processes):
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:p.kill();p.wait()
