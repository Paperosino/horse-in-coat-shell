#!/usr/bin/env python3
"""Exercise the complete hics-motion plugin on Hyprland 0.57 in a nested session.

Set HICS_TEST_MOTION_PLUGIN to a build against the matching 0.57 compositor.
The compositor and matching libraries must be present in PATH and LD_LIBRARY_PATH.
"""
import json,os,subprocess,tempfile,time
from pathlib import Path
from PIL import Image
plugin = os.environ.get('HICS_TEST_MOTION_PLUGIN')
if not plugin or not Path(plugin).is_file():
 raise SystemExit('Set HICS_TEST_MOTION_PLUGIN to the compiled 0.57 plugin')
root_source=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='hics-motion-057-') as name:
 root=Path(name);config=root/'config.lua';config.write_text('package.path='+json.dumps(str(root_source/'shell/assets/hyprland/config/?.lua')+';')+'..package.path\nhl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n')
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
  app=subprocess.Popen(['kitty','--class','org.hics.MotionProbe','-o','background=#d02040','-o','confirm_os_window_close=0','sleep','30'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);processes.append(app)
  for _ in range(80):
   windows=json.loads(ctl('-j','clients')); found=next((x for x in windows if x['class']=='org.hics.MotionProbe'),None)
   if found:break
   time.sleep(.1)
  else:raise RuntimeError('window missing')
  assert ctl('plugin','load',plugin)=='ok'
  address=found['address']
  expr='local w=hl.get_window("address:'+address+'"); return hl.plugin.hics_motion.animate_window(w.address,require("utils.identity").hex(w.stable_id),"to",80,100,150,100,850,700,"","226622","eeee33",0.8)'
  print('animate',ctl('repl',expr))
  time.sleep(.2)
  expr='local w=hl.get_window("address:'+address+'"); local s=hl.plugin.hics_motion.animate_window(w.address,w.stable_id,"state"); return s and string.format("%d,%d,%.3f",s.renderCount,s.paintCount,s.progress) or "none"'
  state=ctl('repl',expr).strip('"');print('state',state)
  renders,paints,progress=state.split(','); assert int(renders)>0 and int(paints)>0 and float(progress)>0
  image=root/'frame.png'; subprocess.run(['grim',str(image)],env=env,check=True,stdout=subprocess.DEVNULL)
  im=Image.open(image).convert('RGB'); colours=im.getcolors(im.width*im.height); green=sum(n for n,(r,g,b) in colours if 25<r<50 and 85<g<120 and 25<b<50)
  print('green',green); assert green>2000
  expr='local w=hl.get_window("address:'+address+'"); return hl.plugin.hics_motion.animate_window(w.address,w.stable_id,"clear")'
  ctl('repl',expr)
  assert ctl('plugin','unload',plugin)=='ok'
  assert comp.poll() is None
  print('PASS: full hics-motion plugin registers Lua, animates client and unloads in Hyprland 0.57.2')
 except Exception:
  print((root/'hypr.log').read_text(errors='replace')[-10000:]);raise
 finally:
  for p in reversed(processes):
   if p.poll() is None:p.terminate()
  for p in reversed(processes):
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:p.kill();p.wait()
