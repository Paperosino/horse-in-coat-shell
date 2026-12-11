#!/usr/bin/env python3
"""Exercise the 0.57 task transformer on a real client in a nested compositor.

Set HICS_TEST_TASK_PLUGIN to a probe built against the target compositor.
Run with matching Hyprland binaries and libraries on PATH/LD_LIBRARY_PATH.
"""
import json,os,subprocess,tempfile,time
from pathlib import Path
from PIL import Image
plugin = os.environ.get('HICS_TEST_TASK_PLUGIN')
if not plugin or not Path(plugin).is_file():
 raise SystemExit('Set HICS_TEST_TASK_PLUGIN to the compiled 0.57 task probe')
with tempfile.TemporaryDirectory(prefix='hics-task-057-') as name:
 root=Path(name);config=root/'config.lua';config.write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n')
 env=dict(os.environ,AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(root/'config'),XDG_STATE_HOME=str(root/'state'),XDG_DATA_HOME=str(root/'data'),XDG_CACHE_HOME=str(root/'cache'));env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
 log=(root/'hypr.log').open('w'); processes=[]
 try:
  comp=subprocess.Popen(['Hyprland','--config',str(config)],env=env,stdout=log,stderr=subprocess.STDOUT);processes.append(comp);instance=None
  for _ in range(100):
   if comp.poll() is not None:raise RuntimeError('compositor exited')
   instance=next((x for x in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if x['pid']==comp.pid),None)
   if instance:break
   time.sleep(.1)
  assert instance
  env.update(WAYLAND_DISPLAY=instance['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=instance['instance'])
  def ctl(*args):return subprocess.check_output(['hyprctl','-i',instance['instance'],*args],env=env,text=True,timeout=10).strip()
  app=subprocess.Popen(['kitty','--class','org.hics.TaskProbe','-o','background=#d02040','-o','confirm_os_window_close=0','sleep','30'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);processes.append(app)
  for _ in range(80):
   if any(x['class']=='org.hics.TaskProbe' for x in json.loads(ctl('-j','clients'))):break
   time.sleep(.1)
  else:raise RuntimeError('window missing')
  image=root/'frame.png'
  subprocess.run(['grim',str(image)],env=env,check=True,stdout=subprocess.DEVNULL)
  before=Image.open(image).convert('RGB')
  assert ctl('plugin','load',plugin)=='ok'
  time.sleep(1)
  if comp.poll() is not None:raise RuntimeError('compositor crashed')
  subprocess.run(['grim',str(image)],env=env,check=True,stdout=subprocess.DEVNULL)
  after=Image.open(image).convert('RGB')
  def red(box, im):
   region=im.crop(box); return sum(n for n,(r,g,b) in region.getcolors(region.width*region.height) if r>130 and g<75 and b<110)
  moved=red((90,110,220,190),after); former=red((500,400,700,600),after)
  print('red target',moved,'former',former,'before',red((500,400,700,600),before))
  assert moved>2000 and former<1000
  assert ctl('plugin','unload',plugin)=='ok'
  assert comp.poll() is None
  print('PASS: Hyprland 0.57.2 task transform draws real client into destination and unloads safely')
 except Exception:
  print((root/'hypr.log').read_text(errors='replace')[-10000:]);raise
 finally:
  for p in reversed(processes):
   if p.poll() is None:p.terminate()
  for p in reversed(processes):
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:p.kill();p.wait()
