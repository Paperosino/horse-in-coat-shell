#!/usr/bin/env python3
"""Exercise fullscreen placement and a real pointer click in a nested compositor."""
import json,os,shutil,subprocess,tempfile,time
from pathlib import Path
from integration_support import require_wayland_session
require_wayland_session()
ROOT=Path(__file__).resolve().parents[1]
def run(native,mode):
 with tempfile.TemporaryDirectory(prefix='hics-desktop-strip-') as directory:
  base=Path(directory);(base/'data/native').mkdir(parents=True);(base/'config/hics').mkdir(parents=True)
  for name in ('hics-bars.so','libhics-render-dispatch.so'):shutil.copy2(native/name,base/'data/native'/name)
  config=ROOT/'shell/assets/hyprland/config'
  (base/'test.lua').write_text('package.path='+json.dumps(str(config/'?.lua')+';')+'..package.path\npackage.preload["scheme.current"]=function()return require("scheme.default")end\nhl.monitor({output="WAYLAND-1",mode="1280x720@60",position="0x0",scale=1})\ndofile('+json.dumps(str(ROOT/'shell/assets/hyprland/layouts.lua'))+')\n')
  (base/'wall.qml').write_text('import QtQuick\nimport Quickshell\nimport Quickshell.Wayland\nPanelWindow {anchors{top:true;bottom:true;left:true;right:true}exclusionMode:ExclusionMode.Ignore;WlrLayershell.layer:WlrLayer.Background;color:"#28405a"}')
  env=dict(os.environ,AQ_BACKEND='wayland',HYPRSTACK_DATA_DIR=str(base/'data'),XDG_CONFIG_HOME=str(base/'config'),XDG_STATE_HOME=str(base/'state'),XDG_DATA_HOME=str(base/'user-data'),XDG_CACHE_HOME=str(base/'cache'));env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
  (base/'config/hics/layouts.json').write_text(json.dumps({'mode':mode}))
  (base/'config/hics/workspaces.json').write_text(json.dumps({"count":10,"per_monitor":True,"monitor_bases":{"WAYLAND-1":0}}))
  if mode=="stacking":
   # Preserve the Lua callback when the shortcut editor overrides or resets the key.
   config_file=base/'test.lua'
   script=config_file.read_text()
   setup='hics_shortcuts=dofile('+json.dumps(str(config.parent/'shortcuts.lua'))+').install()\n'
   config_file.write_text(script.replace('dofile(',setup+'dofile(',1))
   shortcut_file=base/'config/hics/workspace.json'
   shortcut_file.write_text(json.dumps({"shortcuts":{"overrides":{"Capture: Copy text from screen\n":{"keys":["SUPER + SHIFT + U"]}}}}))
  fixtures=ROOT/'tests/fixtures'
  for flag,name in [('client-header','virtual-pointer.h'),('private-code','virtual-pointer-protocol.c')]:
   subprocess.run(['wayland-scanner',flag,fixtures/'wlr-virtual-pointer-unstable-v1.xml',base/name],check=True)
  subprocess.run(['cc',fixtures/'virtual-pointer.c',base/'virtual-pointer-protocol.c','-I',base,'-lwayland-client','-o',base/'pointer'],check=True)
  compositor=wallpaper=app=None
  try:
   with (base/'compositor.log').open('w') as log:compositor=subprocess.Popen(['Hyprland','--config',str(base/'test.lua')],env=env,stdout=log,stderr=subprocess.STDOUT)
   for _ in range(80):
    instance=next((i for i in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if i['pid']==compositor.pid),None)
    if instance:break
    time.sleep(.1)
   assert instance,'Nested compositor did not start'
   def ctl(lua):
    try:return subprocess.check_output(['hyprctl','-i',instance['instance'],'repl',lua],text=True,timeout=5).strip()
    except subprocess.CalledProcessError as e: print(e.output);raise
   appenv=dict(env,WAYLAND_DISPLAY=instance['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=instance['instance'])
   wallpaper=subprocess.Popen(['/usr/share/hics/qs/bin/hics-qs','-p',str(base/'wall.qml')],env=appenv,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
   def wait(fn,timeout=6):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
     if fn():return
     time.sleep(.06)
    raise AssertionError("Timed out: "+str(ctl('return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))[:560])
   app=subprocess.Popen(['kitty','--class','hics.preview.fixture','-o','confirm_os_window_close 0','-o','background=#008866','sleep','40'],env=appenv,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
   wait(lambda:ctl('return hl.get_active_window() ~= nil')=="true")
   def full(value):
    ctl('hl.dispatch(hl.dsp.window.fullscreen_state({window=hl.get_active_window(),internal=%s,client=%s,action="set"}))'%(value,value))
   def snapshot():
    return json.loads(ctl('return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))
   if os.environ.get('HICS_TEST_RELATIVE_MOVES'):
    ctl('hyprstack_layouts.focus(4)')
    wait(lambda:snapshot()['workspace']==4)
    other=subprocess.Popen(['kitty','--class','hics.neighbour','sleep','35'],env=appenv,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
     def active_class():
      return ctl('local w=hl.get_active_window();return w and w.class').strip('"')
     def moved(target):
      scene=snapshot()
      return scene['workspace']==target and any(w['appId']=='hics.neighbour' and w['workspace']==target for w in scene['windows'])
     wait(lambda:moved(4) and active_class()=='hics.neighbour')
     assert snapshot()['workspaces']==[1,4],snapshot()['workspaces']
     ctl('hyprstack_layouts.move_relative(-1)')
     wait(lambda:moved(1),3)
     assert active_class()=='hics.neighbour'
     ctl('hyprstack_layouts.move(4,true)')
     wait(lambda:moved(4))
     ctl('hyprstack_layouts.focus(1)')
     wait(lambda:active_class()=='hics.preview.fixture')
     ctl('hyprstack_layouts.move_relative(1)')
     wait(lambda:snapshot()['workspace']==4 and all(w['workspace']==4 for w in snapshot()['windows']),3)
     assert active_class()=='hics.preview.fixture'
     print('PASS:',mode,'relative moves follow visible neighbours across empty slots',flush=True)
    finally:
     other.terminate()
     other.wait(timeout=5)
    return
   if mode=="stacking":
    def ocr_key():
     binds=json.loads(subprocess.check_output(['hyprctl','-i',instance['instance'],'-j','binds']))
     return [b['key'] for b in binds if b['description']=='Capture: Copy text from screen' and b['modmask']==65]
    assert ocr_key()==['U'],ocr_key()
    shortcut_file.write_text('{}')
    subprocess.run(['hyprctl','-i',instance['instance'],'reload'],check=True)
    wait(lambda:ocr_key()==['T'])
   import socket
   events=socket.socket(socket.AF_UNIX)
   events.connect(str(Path(env['XDG_RUNTIME_DIR'])/'hypr'/instance['instance']/'.socket2.sock'))
   stream=events.makefile('rb')
   def coverage(value):
    # The scrolling fixture can leave an uncovered column even with fullscreen=2.
    if mode=='scrolling': return
    deadline=time.monotonic()+4
    while time.monotonic()<deadline:
     events.settimeout(deadline-time.monotonic())
     data=stream.readline()
     if not data: break
     if f'hics_wallpaper>>{value},WAYLAND-1'.encode() in data: return
    raise AssertionError('missing coverage event')
   full(2)
   coverage(1)
   for alpha,expected in [(0.6,0),(1,1)]:
    ctl('hl.dispatch(hl.dsp.window.set_prop({window=hl.get_active_window(),prop="opacity_fullscreen",value="%s"}))'%alpha)
    coverage(expected)
   wait(lambda: snapshot()['workspace']<0)
   state=snapshot()
   assert state['mode']==mode and state['workspaces']==[1,state['workspace']],state
   ctl('hyprstack_layouts.step(-1)')
   coverage(0)
   wait(lambda:snapshot()['workspace']==1)
   ctl('hyprstack_layouts.step(1)')
   wait(lambda:snapshot()['workspace']==state['workspace'])
   coverage(1)
   full(0)
   coverage(0)
   stream.close()
   events.close()
   wait(lambda:snapshot()['workspace']==1)
   state=snapshot()
   appenv.update(HYPRSTACK_POINTER_WIDTH=str(state["width"]),HYPRSTACK_POINTER_HEIGHT=str(state["height"]))
   js=(ROOT/'shell/services/OverviewLayout.js').read_text().split('\n',1)[1]+"""
const s=JSON.parse(require('fs').readFileSync(0,'utf8'));
const strip=desktopStrip(s,s.width,s.height);
const layout=s.mode==='stacking'?stacking(s,s.width,s.height,s.workspace,strip.bottom):scrolling(s,s.width,s.height,'',1,strip.bottom);
const windows=s.windows.map(w=>({...w,preview:strip.previews[w.address],frame:layout.frames.find(f=>f.address===w.address),world:layout.worldFrames.find(f=>f.address===w.address)}));
console.log(JSON.stringify({...layout,windows,addButton:strip.addButton,desktops:strip.cards,workspace:s.workspace,originalWorkspace:s.workspace,mode:s.mode,monitor:s.monitor}));
"""
   scene=json.loads(subprocess.check_output(['node','-e',js],input=json.dumps(state),text=True))
   ctl('hyprstack_layouts.set_overview(true);return hyprstack_layouts.overview_scene("show",'+json.dumps(json.dumps(scene))+')')
   wait(lambda: snapshot()['renderer'].get('progress',0)>.99)
   from PIL import Image
   subprocess.run(['grim',base/'preview.png'],env=appenv,check=True,timeout=4)
   image=Image.open(base/'preview.png').convert("RGB")
   first=scene['desktops'][0]
   box=tuple(round(v) for v in (first['x'],first['y'],first['x']+first['width'],first['y']+first['height']))
   assert any(g>70 and g>r+45 and g>b+12 for _,(r,g,b) in image.crop(box).getcolors(maxcolors=image.width*image.height)),"Missing green window in desktop preview"
   def pointer(card, target=None, button=272):
    live=snapshot()
    appenv.update(HYPRSTACK_POINTER_WIDTH=str(live["width"]),HYPRSTACK_POINTER_HEIGHT=str(live["height"]))
    def move(c):
     return f"move {round(c['x']+c['width']/2)} {round(c['y']+c['height']/2)}\n"
    events=move(card)+f"button {button} 1\n"+(move(target) if target else "")+f"button {button} 0\n"
    subprocess.run([base/'pointer'],env=appenv,input=events,text=True,check=True,timeout=3,capture_output=True)
   if mode=="stacking":
    before=snapshot()["renderer"]["syntheticFrames"]
    for _ in range(5):
     time.sleep(.7)
     ctl('hyprstack_layouts.overview_scene("heartbeat")')
    idle=snapshot()['renderer']
    assert idle['active'] and idle['syntheticFrames']-before < 5,idle
    # A late scene can contain a deleted client or an address now owned by
    # another stable ID. Neither should inherit the previous animation.
    card,=scene['windows']
    def show_records(records):
     payload=json.dumps(dict(scene,windows=records))
     ctl('return hyprstack_layouts.overview_scene("show",'+json.dumps(payload)+')')
     return [f['address'] for f in snapshot()['renderer']['frames']]
    stale=[dict(card,identity="stale"),dict(card,address="0x0")]
    assert show_records(stale)==[]
    assert show_records(stale+[card,card])==[card['address']]
    assert show_records([card])==[card['address']]
    print('PASS: stale and duplicate overview records do not draw or replace a live client',flush=True)
   pointer(scene['addButton'])
   wait(lambda:snapshot()['workspaces']==[1,2])
   def redraw():
    scene=json.loads(subprocess.check_output(['node','-e',js],input=json.dumps(snapshot()),text=True))
    ctl('return hyprstack_layouts.overview_scene("show",'+json.dumps(json.dumps(scene))+')')
    return scene
   def capture_frames(prefix):
    directory=os.getenv("HICS_STRIP_FRAMES")
    if not directory or mode!="stacking": return
    for progress in (.18,.38,.49,.59,.73,.88):
     wait(lambda:snapshot()['renderer']['cardProgress']>=progress)
     x,y=int(live['width']/2)-220,int(scene['desktops'][0]['y'])-8
     subprocess.run(['grim','-g',f'{x},{y} 440x110',Path(directory)/f"{prefix}-{progress}.png"],env=appenv,check=True,timeout=4)
   live=snapshot()
   scene=redraw()
   capture_frames("add")
   wait(lambda:snapshot()['renderer']['cardProgress']==1)
   assert snapshot()['renderer']['liquidFrames']>0
   # Release in the gutter, just outside both cards.
   first,second=scene['desktops']
   gap=(first['x']+first['width']+second['x'])/2
   pointer(first,dict(x=gap,y=second['y'],width=0,height=second['height']))
   wait(lambda:snapshot()['workspaces']==[2,1])
   def check_numbers(ids):
    slots=Path(env["XDG_RUNTIME_DIR"])/f"hics-layouts-{instance['instance']}.json"
    panel=json.loads(slots.read_text())["desktopSlots"]["WAYLAND-1"]
    for number,physical in enumerate(ids,1):
     assert panel[str(number)]==physical,panel
     assert ctl(f'return hyprstack_layouts.workspace_target({number},hl.get_active_monitor())')==str(physical)
     assert ctl(f'return hyprstack_layouts.workspace_number({physical},hl.get_active_monitor())')==str(number)
   check_numbers([2,1])
   ctl('hyprstack_layouts.focus(1)')
   wait(lambda:snapshot()['workspace']==2)
   ctl('hyprstack_layouts.focus(2)')
   wait(lambda:snapshot()['workspace']==1)
   scene=redraw()
   ctl('hyprstack_layouts.step(-1)')
   wait(lambda:snapshot()['workspace']==2)
   ctl('hyprstack_layouts.step(1)')
   wait(lambda:snapshot()['workspace']==1)
   # Recreate the unused card after visiting it, then restore the original order.
   if len(snapshot()['workspaces'])==1:
    scene=redraw()
    wait(lambda:snapshot()["renderer"]["cardProgress"]==1)
    pointer(scene['addButton'])
    wait(lambda:len(snapshot()['workspaces'])==2)
    scene=redraw()
    wait(lambda:snapshot()['renderer']['cardProgress']==1)
   if snapshot()['workspaces']==[2,1]:
    scene=redraw()
    wait(lambda:snapshot()['renderer']['cardProgress']==1)
    pointer(*scene['desktops'])
   wait(lambda:snapshot()['workspaces']==[1,2])
   check_numbers([1,2])
   scene=redraw()
   def settled():
    wait(lambda:snapshot()['renderer']['cardProgress']==1 and not snapshot()['renderer']['flights'])
   def remove(card):
    pointer(card,button=273)
    menu=snapshot()['renderer']['menu']
    assert menu and menu['height']>60,menu
    pointer(dict(x=menu['x'],y=menu['y']+48,width=menu['width'],height=42))
    result=snapshot()
    assert result['input']['applied'] and result['renderer']['active'],result
    return result
   settled()
   pointer(snapshot()['renderer']['frames'][0]['visual'],scene['desktops'][1])
   after_drop=snapshot()
   event=after_drop['input']
   assert event.get('applied') and event['workspace']==2,event
   assert after_drop['workspace']==1 and after_drop['windows'][0]['workspace']==2,after_drop
   scene=redraw()
   assert snapshot()['renderer']['flights']==1
   settled()
   merged=remove(scene['desktops'][1])
   assert merged['workspaces']==[1] and merged['windows'][0]['workspace']==1
   scene=redraw()
   assert snapshot()['renderer']['flights']==1
   capture_frames('remove')
   settled()
   pointer(scene['desktops'][0],button=273)
   assert snapshot()['renderer']['menu']['height']<60
   pointer(scene['desktops'][0])
   assert snapshot()['renderer']['active']
   pointer(scene['addButton'])
   wait(lambda:snapshot()['workspaces']==[1,2])
   scene=redraw()
   settled()
   card=scene['desktops'][1]
   x,y=round(card['x']+card['width']/2),round(card['y']+card['height']/2)
   subprocess.run([base/'pointer'],env=appenv,input=f'move {x} {y}\nbutton 272 1\nbutton 272 0\n',text=True,check=True,timeout=3,capture_output=True)
   def accepted():
    event=snapshot().get('input',{})
    return event.get('action')=='accept' and event.get('workspace')==2
   wait(accepted)
   ctl('hyprstack_layouts.overview_activate("","",2,"WAYLAND-1");hyprstack_layouts.overview_scene("close",true);hyprstack_layouts.set_overview(false)')
   wait(lambda: snapshot()['workspace']==2)
   ctl('hyprstack_layouts.step(1)')
   assert snapshot()['workspace']==2
   if mode=="stacking":
    ctl('hyprstack_layouts.step(-1)')
    wait(lambda:snapshot()['workspace']==1)
    ctl('hyprstack_layouts.action("minimize")')
    wait(lambda:snapshot()['windows'][0]['minimized'])
    time.sleep(.7)
    ctl('hyprstack_layouts.set_overview(true)')
    scene=redraw()
    wait(lambda:snapshot()['renderer']['progress']>.99)
    subprocess.run(['grim',base/'hidden.png'],env=appenv,check=True,timeout=4)
    hidden=Image.open(base/'hidden.png').convert('RGB')
    assert any(g>70 and g>r+45 and g>b+12 for _,(r,g,b) in hidden.getcolors(maxcolors=hidden.width*hidden.height)), "Missing minimized window"
    tile=scene['desktops'][0]
    pixel=hidden.getpixel(tuple(int(tile[k]+tile[d]/2) for k,d in [('x','width'),('y','height')]))
    assert max(abs(a-b) for a,b in zip(pixel,(40,64,90)))<8,pixel
    ctl('hyprstack_layouts.overview_scene("reset");hyprstack_layouts.set_overview(false)')
    assert snapshot()['windows'][0]['minimized']
    ctl('hyprstack_layouts.set_overview(true)')
    scene=redraw()
    wait(lambda:snapshot()['renderer']['progress']>.99)
    assert snapshot()['workspaces']==[1,2]
    scene=redraw()
    wait(lambda:snapshot()['renderer']['cardProgress']==1)
    pointer(snapshot()['renderer']['frames'][0]['visual'],scene['desktops'][1])
    assert snapshot()["input"].get("applied")
    wait(lambda:snapshot()['windows'][0]['workspace']==2)
    assert snapshot()['windows'][0]['minimized']
    scene=redraw()
    settled()
    merged=remove(scene['desktops'][1])
    assert merged['windows'][0]['minimized'] and merged['windows'][0]['workspace']==1
    ctl('hyprstack_layouts.overview_scene("reset");hyprstack_layouts.set_overview(false)')
    wait(lambda:snapshot()['workspace']==1)
    assert snapshot()['windows'][0]['minimized']
    ctl('hyprstack_layouts.set_overview(true)')
    redraw()
    wait(lambda:snapshot()['renderer']['progress']>.99)
    b=snapshot()['renderer']['frames'][0]['visual']
    pointer(dict(x=b['x']+b['width']-28,y=b['y'],width=28,height=28))
    assert snapshot()["input"]["closeWindows"][0]["identity"]==state["windows"][0]["identity"]
    wait(lambda:not snapshot()['windows'])
    assert snapshot()['renderer']['active']
   if mode=="tiling":
    # The first occupied desktop has no predecessor. Merge both clients to its right.
    ctl('hyprstack_layouts.step(-1)')
    wait(lambda:snapshot()['workspace']==1)
    other=subprocess.Popen(['kitty','--class','hics.second.fixture','sleep','30'],env=appenv,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
     wait(lambda:len(snapshot()['windows'])==2)
     ctl('hyprstack_layouts.set_overview(true)')
     scene=redraw()
     wait(lambda:snapshot()['renderer']['progress']>.99)
     assert snapshot()['workspaces']==[1,2]
     scene=redraw()
     settled()
     ids={w['identity'] for w in scene['windows']}
     result=remove(scene['desktops'][0])
     assert result['workspaces']==[2] and result['workspace']==2,result
     check_numbers([2,1])  # Super+2 now addresses the freed physical slot.
     assert {w['identity'] for w in result['windows'] if w['workspace']==2}==ids
     redraw()
     assert snapshot()['renderer']['flights']==2
     settled()
    finally:
     other.terminate()
     other.wait(timeout=5)
   if mode=="scrolling":
    ctl('hyprstack_layouts.set_overview(true)')
    for _ in range(14):
     ctl('hyprstack_layouts.desktop_state(hl.get_active_monitor(), {action="add"})')
    bank=snapshot()['workspaces']
    assert len(bank)==16 and len(set(bank))==16 and bank[-1]>10,bank
    ctl(f'hyprstack_layouts.desktop_state(hl.get_active_monitor(), {{action="reorder",source={bank[-1]},target={bank[0]}}})')
    bank=[bank[-1],*bank[:-1]]
    check_numbers(bank)
    ctl('hyprstack_layouts.set_overview(false);hyprstack_layouts.focus(2)')
    wait(lambda:snapshot()['workspace']==1 and ctl('return hl.get_active_window() ~= nil')=="true")
    ctl('hyprstack_layouts.move(1,true)')
    wait(lambda:snapshot()['workspace']==bank[0] and snapshot()['windows'][0]['workspace']==bank[0])
    ctl('hyprstack_layouts.move_relative(1)')
    wait(lambda:snapshot()['workspace']==1 and snapshot()['windows'][0]['workspace']==1)
    ctl('hyprstack_layouts.set_overview(true)')
    delay=63 if os.getenv('HICS_TEST_SLOW_LAUNCH') else 2
    for index in [2,15]:
     request=dict(argv=['python3','-c',f'import time,os,sys;time.sleep({delay});os.execvp("kitty",["kitty","--class",sys.argv[1],"sleep","8"])',f'hics.late.{index}'],cwd=str(base),workspace=bank[index],monitor="WAYLAND-1")
     assert ctl('return hyprstack_layouts.overview_launch('+json.dumps(json.dumps(request))+')')=="true"
    ctl('hyprstack_layouts.set_overview(false);hyprstack_layouts.focus_id(1,hl.get_active_monitor())')
    wait(lambda:len([w for w in snapshot()['windows'] if w['appId'].startswith('hics.late.')])==2,delay+8)
    actual={w['appId']:w['workspace'] for w in snapshot()['windows']}
    assert all(actual.get(f'hics.late.{i}')==bank[i] for i in [2,15]),actual
    assert snapshot()['workspaces']==bank
   print("PASS",mode,flush=True)
  except Exception:
   print((base/'compositor.log').read_text()[-1200:])
   raise
  finally:
   for process in (app,wallpaper,compositor):
    if process and process.poll() is None:
     process.terminate()
     try:process.wait(timeout=5)
     except subprocess.TimeoutExpired:process.kill();process.wait()

for mode in ["stacking","tiling","scrolling"]:
 run(Path(os.environ.get('HICS_TEST_NATIVE_DIR', ROOT/'build')),mode)
