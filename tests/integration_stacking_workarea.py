#!/usr/bin/env python3
"""Fullscreen -> stacking maximize with late real layer-shell reservations."""
import json,os,shutil,subprocess,tempfile,time
from pathlib import Path
from integration_support import require_wayland_session,resize_nested_compositor
require_wayland_session()
ROOT=Path(__file__).resolve().parents[1]
LAYOUTS=Path(os.environ.get('HICS_TEST_LAYOUTS',ROOT/'shell/assets/hyprland/layouts.lua'))
OUTPUT_SCALE=float(os.environ.get('HICS_TEST_OUTPUT_SCALE','1'));assert 1<=OUTPUT_SCALE<=2
with tempfile.TemporaryDirectory(prefix='hics-workarea-') as directory:
 base=Path(directory);(base/'config/hics').mkdir(parents=True);(base/'native').mkdir()
 for name in ('libhics-render-dispatch.so','hics-bars.so','hics-window-management.so','libspatialoverview.so'):
  source=Path(os.environ['HICS_TEST_NATIVE_DIR'])/name if os.environ.get('HICS_TEST_NATIVE_DIR') else next(p for p in (ROOT/'build'/name,ROOT/'build/third_party/phantomat'/name) if p.exists())
  shutil.copy2(source,base/'native'/name)
 (base/'config/hics/layouts.json').write_text('{"mode":"stacking"}')
 lua=base/'test.lua';lua.write_text('package.path='+json.dumps(str(ROOT/'shell/assets/hyprland/config/?.lua')+';')+'..package.path\npackage.preload["scheme.current"]=function()return require("scheme.default")end\nhl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale='+str(OUTPUT_SCALE)+'})\ndofile('+json.dumps(str(ROOT/'shell/assets/hyprland/config/hyprland/animations.lua'))+')\ndofile('+json.dumps(str(ROOT/'shell/assets/hyprland/config/hyprland/gestures.lua'))+')\ndofile('+json.dumps(str(LAYOUTS))+')\n')
 control=base/'panels.json';control.write_text('{"edge":"bottom","depth":72,"visible":true}')
 (base/'panels.qml').write_text('''import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
ShellRoot {
 id:root
 property string edge:"bottom"
 property int depth:72
 property bool shown:true
 FileView {path:"'''+str(control)+'''";watchChanges:true;onFileChanged:reload();onLoaded:{const value=JSON.parse(text());root.edge=value.edge;root.depth=value.depth;root.shown=value.visible;}}
 PanelWindow {
  anchors.left:root.edge==="left";anchors.right:root.edge==="right"
  anchors.top:root.edge==="top";anchors.bottom:root.edge==="bottom"
  implicitWidth:root.edge==="left"||root.edge==="right"?root.depth:200
  implicitHeight:root.edge==="top"||root.edge==="bottom"?root.depth:200
  exclusiveZone:root.shown?root.depth:0
  WlrLayershell.layer:WlrLayer.Top
  WlrLayershell.namespace:"hics-workarea-dock"
  WlrLayershell.keyboardFocus:WlrKeyboardFocus.None
  color:"#53507a";mask:Region{}
 }
 // A second panel ensures the compositor's combined reservation is respected.
 PanelWindow {
  anchors.top:true;anchors.left:true;anchors.right:true
  implicitHeight:36;exclusiveZone:root.shown?36:0
  WlrLayershell.layer:WlrLayer.Top
  WlrLayershell.namespace:"hics-workarea-bar"
  WlrLayershell.keyboardFocus:WlrKeyboardFocus.None
  color:"#333044";mask:Region{}
 }
}''')
 env=dict(os.environ,AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(base/'config'),XDG_DATA_HOME=str(base/'data'),XDG_STATE_HOME=str(base/'state'),XDG_CACHE_HOME=str(base/'cache'),HYPRSTACK_DATA_DIR=str(base));env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
 compositor=None;apps=[];panel=None
 try:
  with (base/'compositor.log').open('w') as log:compositor=subprocess.Popen(['Hyprland','--config',str(lua)],env=env,stdout=log,stderr=subprocess.STDOUT)
  for _ in range(100):
   instance=next((i for i in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if i['pid']==compositor.pid),None)
   if instance:break
   assert compositor.poll() is None
   time.sleep(.1)
  assert instance;resize_nested_compositor(compositor.pid)
  env.update(WAYLAND_DISPLAY=instance['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=instance['instance'])
  def ctl(*args):
   result=subprocess.run(['hyprctl','-i',instance['instance'],*args],env=env,capture_output=True,text=True,timeout=10)
   assert result.returncode==0,result.stdout+result.stderr;return result.stdout.strip()
  def wait(check,description):
   end=time.monotonic()+6
   while time.monotonic()<end:
    if check():return
    assert compositor.poll() is None,(base/'compositor.log').read_text()[-4000:]
    time.sleep(.05)
   raise AssertionError(description)
  def monitor():return json.loads(ctl('monitors','-j'))[0]
  def reserve(edge,depth,shown):
   temp=control.with_suffix('.tmp');temp.write_text(json.dumps(dict(edge=edge,depth=depth,visible=shown)));temp.replace(control)
  def window(pid):return next((w for w in json.loads(ctl('clients','-j')) if w['pid']==pid),None)
  def command(window,body):return ctl('eval','local w=hl.get_window('+json.dumps('address:'+window['address'])+');'+body)
  def action(w,op):return ctl('eval','hyprstack_layouts.action('+json.dumps(op)+','+json.dumps(w['address'])+')')
  if os.environ.get('HICS_TEST_CANVAS_WORKAREA'):
   ctl('plugin','load',str(base/'native/libspatialoverview.so'))
   wait(lambda:ctl('repl','return type(hl.plugin.spatialoverview)')=='table','No canvas plugin')
  with (base/'panels.log').open('w') as log:panel=subprocess.Popen(['/usr/share/hics/qs/bin/hics-qs','-p',str(base/'panels.qml')],env=env,stdout=log,stderr=subprocess.STDOUT)
  wait(lambda:monitor()['reserved'][3]>=70,'Panel did not reserve bottom edge')
  if os.environ.get('HICS_TEST_ROLES'):
   import shlex
   binary=base/'roles'
   flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','Qt6Widgets'],text=True))
   subprocess.run(['c++','-fPIC',str(ROOT/'tests/fixtures/window-roles.cpp'),*flags,'-o',binary],check=True)
   from itertools import product
   modes=['stacking','tiling','scrolling']
   if os.environ.get('HICS_TEST_CANVAS_WORKAREA'): modes.append('canvas')
   for mode,platform in product(modes, ('wayland','xcb')):
    if ctl('repl','return hyprstack_layouts.mode()').strip('"')!=mode:
     assert ctl('repl',f'return hyprstack_layouts.set_mode("{mode}")')=='true'
    client=dict(env,QT_QPA_PLATFORM=platform)
    if platform=='xcb':
     client['DISPLAY']=ctl('repl','return os.getenv("DISPLAY")').strip('"')
     assert client['DISPLAY'].startswith(':') and client['DISPLAY']!=os.environ.get('DISPLAY')
    process=subprocess.Popen([binary],env=client,stdin=subprocess.PIPE);apps.append(process)
    def named(title):
     return next((w for w in json.loads(ctl('clients','-j')) if w['pid']==process.pid and w['title']==title),None)
    def role(w):
     return ctl('repl','local w=hl.get_window("address:'+w['address']+'"); local r=hyprstack_layouts.relations.get(w); return r and (r.kind.." "..(r.address or "-")) or "none"')
    wait(lambda:named('Owner'),'Missing owner')
    owner=named('Owner')
    for key,title in [('s','Second'),('f','Fixed'),('u','Utility'),('p','Picture-in-Picture'),('c','Child'),('m','Modal')]:
     if key=='u' and platform!='xcb': continue
     process.stdin.write(key.encode());process.stdin.flush()
     wait(lambda:named(title),'Missing '+title)
     w=named(title)
     print(mode,platform,title,role(w),w['floating'],w['pinned'],flush=True)
     if title=='Second':
      assert role(w)=='normal -'
      wait(lambda:named(title)['floating']==(mode in ('stacking','canvas')),'Second window did not follow layout')
     elif title=='Picture-in-Picture': wait(lambda:named(title)['pinned'] and named(title)['floating'],'PiP is not pinned')
     else:
      assert w['floating'],w
      if title=='Fixed': assert role(w)=='fixed -'
      if title=='Utility': assert role(w)=='utility -'
      if title=='Child': assert role(w)=='child '+owner['address']
      if title=='Modal':
       assert role(w)=='modal '+owner['address']
       command(owner,'hl.dispatch(hl.dsp.focus({window=w}))')
       wait(lambda:json.loads(ctl('activewindow','-j')).get('address')==w['address'],'Parent stole modal focus')
    process.terminate();process.wait(timeout=5)
   ctl('eval','hyprstack_layouts.set_mode("stacking")')
   print('PASS: independent, constrained, pinned, transient and modal windows on both backends',flush=True)
   if os.environ['HICS_TEST_ROLES']=='only': raise SystemExit(0)
  if os.environ.get('HICS_TEST_MEDIA_VIEWER'):
   import shlex
   binary=base/'viewer'
   flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','Qt6Widgets'],text=True))
   subprocess.run(['c++','-fPIC',str(ROOT/'tests/fixtures/telegram-viewer.cpp'),*flags,'-o',binary],check=True)
   def launch(*args):
    p=subprocess.Popen([binary,*args],env=env,stdin=subprocess.PIPE);apps.append(p)
    wait(lambda:window(p.pid),'Fixture did not map')
    return p
   def send(c):
    tg.stdin.write(c.encode());tg.stdin.flush()
   def viewer():
    return next((x for x in json.loads(ctl('clients','-j')) if x['title'] in ('Просмотр медиа','Photo 2')),None)
   def focus(w):command(w,'hl.dispatch(hl.dsp.focus({window=w}))')
   def active(p):return json.loads(ctl('activewindow','-j')).get('pid')==p.pid
   assert ctl('repl','return type(hyprstack_layouts)')=='table',ctl('configerrors')
   assert ctl('repl','return type(hl.plugin.hics_windows.relation)')=='function',ctl('configerrors')
   browser=launch('browser')
   for variant in ((), ('transient',)):
    tg=launch(*variant)
    for background in (False,True):
     send('o')
     wait(lambda:viewer() and viewer()['fullscreen']==2,'Viewer not fullscreen')
     focus(window(browser.pid))
     wait(lambda:active(browser) and viewer()['fullscreen']==0 and viewer()['fullscreenClient']==2,'Exclusive fullscreen not released')
     send('t')
     wait(lambda:viewer()['title']=='Photo 2','Viewer title did not change')
     if not background:
      focus(viewer())
      wait(lambda:viewer()['fullscreen']==2,'Fullscreen not restored')
     send('c')
     wait(lambda:not viewer() and active(browser if background else tg),'Wrong focus after closing viewer')
    print('PASS: shared-process media viewer, fullscreen suspension and foreground/background close',flush=True)
    tg.terminate();tg.wait(timeout=5)
   browser.terminate();browser.wait(timeout=5)
  for klass in ('org.hics.WorkareaFixture','code'):
   if os.environ.get("HICS_TEST_SPECIAL"):
    ctl("eval",'hl.dispatch(hl.dsp.focus({workspace="special:music"}))')
   app=subprocess.Popen(['kitty','--class',klass,'--title','Fullscreen work area','-o','confirm_os_window_close=0','sleep','120'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);apps.append(app)
   wait(lambda:bool(window(app.pid)),'Application did not map');time.sleep(1)
   w=window(app.pid)
   if os.environ.get("HICS_TEST_SPECIAL"):assert w["workspace"]["name"]=="special:music"
   action(w,'maximize-unset')
   command(w,'hl.dispatch(hl.dsp.window.resize({window=w,x=500,y=280,relative=false}));hl.dispatch(hl.dsp.window.move({window=w,x=180,y=180,relative=false}));hl.dispatch(hl.dsp.focus({window=w}))');time.sleep(.5)
   action(w,'remember-stacking')
   bar=float(ctl('repl','return hl.plugin.hyprbars.titlebar_height('+json.dumps(w['address'])+','+json.dumps(w['stableId'])+')'))
   def snap(zone):
    args=','.join(json.dumps(arg) for arg in (w['address'],w['stableId'],zone,'WAYLAND-1'))
    assert ctl('repl','return hyprstack_layouts.snap('+args+')')=='true'
   if os.environ.get('HICS_TEST_RELOCATE'):
    def relocate(x,y):
     ctl('eval',f'hl.monitor({{output="WAYLAND-1",mode="1280x900@60",position="{x}x{y}",scale={OUTPUT_SCALE}}})')
     wait(lambda:(monitor()['x'],monitor()['y'])==(x,y),'Output did not move')
    for mode in ('maximize','minimize','snap','normal'):
     if mode=='snap':snap('bottom-right')
     if mode=='maximize':
      action(w,'maximize-set')
      wait(lambda:window(app.pid)['fullscreenClient']==1,'Maximize failed')
     if mode=='minimize':
      action(w,'minimize')
      wait(lambda:'hyprstack-minimized-' in window(app.pid)['workspace']['name'],'Minimize failed')
     relocate(480,240)
     if mode=='maximize':action(w,'maximize-unset')
     if mode=='minimize':action(w,'restore')
     if mode=='snap':action(w,'drag-restore')
     wait(lambda:window(app.pid)['at']==[660,420] and window(app.pid)['size']==[500,280],
          'Lost relative position after moving output in '+mode)
     print('PASS:',klass,mode,'keeps relative location on translated output',flush=True)
     relocate(0,0)
     wait(lambda:window(app.pid)['at']==[180,180],'Float did not follow returning output')
    app.terminate();app.wait(timeout=3)
    continue
   def snapped(output='WAYLAND-1',upper=False):
    win=window(app.pid);m=next(m for m in json.loads(ctl('monitors','-j')) if m['name']==output)
    if win['monitor']!=m['id']:return False
    left,top,right,bottom=m['reserved']
    width=round(m['width']/m['scale'])-left-right
    height=round(m['height']/m['scale'])-top-bottom
    # The lower-right slot owns the remainder after rounding both split points.
    split=(height+1)//2
    expected=[m['x']+left+(width+1)//2,m['y']+top+(0 if upper else split)+bar,width//2,(split if upper else height//2)-bar]
    return max(abs(a-b) for a,b in zip(win['at']+win['size'],expected))<=1 and win['fullscreenClient']==0
   snap('bottom-right')
   wait(snapped,'Initial corner snap failed')
   if os.environ.get('HICS_TEST_CANVAS_WORKAREA'):
    def switch(mode):
     assert ctl('repl',f'return hyprstack_layouts.set_mode("{mode}")')=='true'
     wait(lambda:ctl('repl','return hyprstack_layouts.mode()').strip('"')==mode,'Mode switch failed')
    switch('canvas')
    reserve('right',108,True)
    wait(lambda:monitor()['reserved'][2]>=108,'No new reservation on canvas')
    switch('stacking')
    wait(snapped,'Corner restored using the pre-canvas work area')
    action(w,'drag-restore')
    wait(lambda:window(app.pid)['at']+window(app.pid)['size']==[180,180,500,280],'Lost original floating rectangle')
    action(w,'maximize-set')
    wait(lambda:window(app.pid)['fullscreenClient']==1,'Maximize failed')
    switch('canvas')
    reserve('bottom',72,True)
    wait(lambda:monitor()['reserved'][3]>=72,'No bottom dock on canvas')
    switch('stacking')
    def maximized():
     client=window(app.pid)
     return client['fullscreenClient']==1 and client['at'][1]+client['size'][1]==round(monitor()['height']/OUTPUT_SCALE)-72
    wait(maximized,'Maximized window under dock on canvas exit')
    action(w,'maximize-unset')
    wait(lambda:window(app.pid)['at']+window(app.pid)['size']==[180,180,500,280],'Canvas replaced normal size')
    print('PASS:',klass,'snapped and maximized windows refit on canvas exit',flush=True)
    switch('canvas')
    ctl('eval',f'hl.monitor({{output="WAYLAND-1",mode="1280x900@60",position="480x240",scale={OUTPUT_SCALE}}})')
    wait(lambda:monitor()['x']==480,'Output did not move on canvas')
    switch('stacking')
    wait(lambda:window(app.pid)['at']==[660,420],'Canvas restored a float at stale global coordinates')
    switch('canvas')
    ctl('eval',f'hl.monitor({{output="WAYLAND-1",mode="1280x900@60",position="0x0",scale={OUTPUT_SCALE}}})')
    wait(lambda:monitor()['x']==0,'Output did not return')
    reserve('top',200,True)
    wait(lambda:monitor()['reserved'][1]>=236,'No combined top reservation on canvas')
    switch('stacking')
    wait(lambda:window(app.pid)['at']==[180,236+bar],'Canvas restored a float under the top dock')
    reserve('bottom',72,True)
    wait(lambda:monitor()['reserved'][3]>=72,'Cannot reset dock')
    command(w,'hl.dispatch(hl.dsp.window.move({window=w,x=-80,y=180,relative=false}))')
    wait(lambda:window(app.pid)['at']==[-80,180],'Failed to place partially outside the display')
    switch('canvas')
    switch('stacking')
    wait(lambda:window(app.pid)['at']==[-80,180],'Canvas reset intentional offscreen placement')
    print('PASS:',klass,'canvas keeps monitor-relative positions, reservations and manual placement',flush=True)
    app.terminate();app.wait(timeout=3)
    continue
   if os.environ.get('HICS_TEST_SNAP_MONITOR') or os.environ.get('HICS_TEST_UNPLUG'):
    ctl('eval','hl.monitor({output="HICS-SIDE",mode="1600x1000@60",position="1280x0",scale=1})')
    assert ctl('output','create','headless','HICS-SIDE')=='ok'
    wait(lambda:len(json.loads(ctl('monitors','-j')))==2,'No second output')
    command(w,'hl.dispatch(hl.dsp.focus({window=w}))')
    ctl('eval','hyprstack_layouts.move_monitor("right")')
    wait(lambda:snapped('HICS-SIDE'),'Snap did not fit second output')
    if os.environ.get('HICS_TEST_UNPLUG'):
     home=window(app.pid)['workspace']['id']
     def listed(output):
      scene=json.loads(ctl('repl','return hyprstack_layouts.overview_snapshot('+json.dumps(output)+')'))
      return any(item['address']==w['address'] and item['minimized'] and item['workspace']==home
                 for item in scene.get('windows',[]))
     action(w,'minimize')
     wait(lambda:'hyprstack-minimized-' in window(app.pid)['workspace']['name'],'Minimize failed')
     wait(lambda:listed('HICS-SIDE'),'Missing minimized window before unplug')
     assert ctl('output','remove','HICS-SIDE')=='ok'
     wait(lambda:len(json.loads(ctl('monitors','-j')))==1,'Second output remained connected')
     wait(lambda:listed('WAYLAND-1'),'Lost minimized window in overview after unplug')
     state=Path(env['XDG_RUNTIME_DIR'])/('hics-layouts-'+instance['instance']+'.json')
     hidden=json.loads(state.read_text())['windows'][w['address']]['minimized']
     assert hidden['monitor']=='WAYLAND-1',hidden
     assert ctl('reload')=='ok'
     wait(lambda:listed('WAYLAND-1'),'Lost migrated client on reload')
     action(w,'restore')
     wait(lambda:snapped() and window(app.pid)['workspace']['id']==home,'Lost original desktop or corner after unplug')
     action(w,'drag-restore')
     wait(lambda:window(app.pid)['at']+window(app.pid)['size']==[180,180,500,280],'Lost original floating rectangle after unplug')
     assert ctl('output','create','headless','HICS-SIDE')=='ok'
     wait(lambda:len(json.loads(ctl('monitors','-j')))==2,'No second output on reconnect')
     snap('bottom-right')
     command(w,'hl.dispatch(hl.dsp.focus({window=w}))')
     ctl('eval','hyprstack_layouts.move_monitor("right")')
     wait(lambda:snapped('HICS-SIDE'),'Snap did not follow reconnected output')
     assert ctl('output','remove','HICS-SIDE')=='ok'
     wait(snapped,'Visible snapped window lost slot on unplug')
     action(w,'drag-restore')
     wait(lambda:window(app.pid)['at']+window(app.pid)['size']==[180,180,500,280],'Lost visible floating rectangle after unplug')
     app.terminate();app.wait(timeout=3)
     print('PASS:',klass,'visible and minimized clients survive output removal, restore and unsnap',flush=True)
     continue
    ctl('eval','hyprstack_layouts.move_monitor("up")')
    wait(lambda:snapped('HICS-SIDE',True),'Cannot shift a snapped corner up')
    ctl('eval','hyprstack_layouts.move_monitor("left")')
    wait(lambda:snapped(upper=True),'Lost new corner on return to primary output')
    resize_nested_compositor(compositor.pid,1100,800)
    wait(lambda:monitor()['width']==1100 and snapped(upper=True),'Resize restored stale corner')
    action(w,'drag-restore')
    wait(lambda:window(app.pid)['at']+window(app.pid)['size']==[180,180,500,280],'Lost original floating rectangle')
    assert ctl('output','remove','HICS-SIDE')=='ok'
    resize_nested_compositor(compositor.pid)
    app.terminate();app.wait(timeout=3)
    print('PASS:',klass,'corner and floating restore follow keyboard output moves',flush=True)
    continue
   reserve('left',85,True)
   wait(lambda:monitor()['reserved'][0]>=85,'Left dock missing')
   wait(snapped,'Corner snap did not follow dock relocation')
   reserve('top',81,True)
   wait(lambda:monitor()['reserved'][1]>=117,'Combined top reservations missing')
   wait(snapped,'Corner snap did not follow top panels')
   action(w,'minimize')
   wait(lambda:'hyprstack-minimized-' in window(app.pid)['workspace']['name'],'Minimize failed')
   reserve('bottom',93,True)
   wait(lambda:monitor()['reserved'][3]>=93,'Bottom dock missing')
   assert 'hyprstack-minimized-' in window(app.pid)['workspace']['name']
   action(w,'restore')
   wait(snapped,'Restored snap used stale work area')
   action(w,'fullscreen')
   wait(lambda:window(app.pid)['fullscreen']==2,'Snapped fullscreen failed')
   reserve('right',79,True)
   wait(lambda:monitor()['reserved'][2]>=79,'Right dock missing')
   action(w,'fullscreen')
   wait(snapped,'Fullscreen exit did not recover corner')
   resize_nested_compositor(compositor.pid,1100,800)
   wait(lambda:monitor()['width']==1100,'Output did not shrink')
   wait(snapped,'Corner snap escaped smaller output')
   resize_nested_compositor(compositor.pid)
   wait(lambda:monitor()['width']==1280,'Output did not grow')
   wait(snapped,'Corner snap did not grow with output')
   for mode,edge,depth in (('tiling','left',75),('scrolling','right',61)):
    ctl('eval',f'hyprstack_layouts.set_mode("{mode}")')
    wait(lambda:not window(app.pid)['floating'],'Window stayed floating in '+mode)
    if mode=='scrolling':
     wait(lambda:ctl('repl','local w=hl.get_window("address:'+w['address']+'");return w.layout and w.layout.column~=nil')=='true','No scrolling column')
    reserve(edge,depth,True)
    wait(lambda:monitor()['reserved'][0 if edge=='left' else 2]>=depth,'Side dock not moved')
    ctl('eval','hyprstack_layouts.set_mode("stacking")')
    wait(snapped,'Corner not recovered after '+mode)
   print('PASS:',klass,'corner survives tiling, stacking and scrolling round trips',flush=True)
   action(w,'drag-restore')
   wait(lambda:window(app.pid)['size']==[500,280],'Lost original size after snap changes')
   print('PASS:',klass,'corner follows panel edges, minimize/restore and output resize',flush=True)
   def fits():
    win=window(app.pid);m=monitor();left,top,right,bottom=m['reserved'];width=m['width']/m['scale'];height=m['height']/m['scale']
    expected=[m['x']+left,m['y']+top+bar,width-left-right,height-top-bottom-bar]
    actual=win['at']+win['size']
    return max(abs(a-b) for a,b in zip(actual,expected))<=1 and win['fullscreenClient']==1
   action(w,'maximize-set');wait(fits,'Cannot maximize before relocating dock')
   reserve('top',164,True)
   wait(lambda:monitor()['reserved'][1]>=200,'Top reservation missing')
   wait(fits,'Maximized window overlaps top panels')
   action(w,'maximize-unset')
   wait(lambda:window(app.pid)['fullscreenClient']==0 and window(app.pid)['size']==[500,280],'Lost original floating size')
   wait(lambda:abs(window(app.pid)['at'][1]-200-bar)<=1,'Restored window misplaced under top panels')
   ctl('eval','hyprstack_layouts.move_monitor("down")')
   floor=round(monitor()['height']/monitor()['scale'])
   wait(lambda:abs(window(app.pid)['at'][1]+280-floor)<=1,'Move down reserved a phantom bottom panel')
   print('PASS:',klass,'restore and move down respect combined top reservations',flush=True)
   reserve('bottom',72,True)
   wait(lambda:monitor()['reserved'][3]>=72,'Bottom dock not reset')
   command(w,'hl.dispatch(hl.dsp.window.move({window=w,x=180,y=180,relative=false}))')
   wait(lambda:window(app.pid)['at']==[180,180],'Failed to reset window position')
   for edge,depth in (('bottom',72),('left',88),('right',64),('top',80)):
    reserve(edge,depth,True);time.sleep(.3)
    action(w,'maximize-set');wait(fits,'Initial maximize does not fit '+edge)
    command(w,'hl.dispatch(hl.dsp.window.fullscreen_state({window=w,internal=2,client=2,action="set"}))');time.sleep(.2)
    wait(lambda:window(app.pid)['fullscreen']==2,'No exclusive fullscreen')
    reserve(edge,depth,False);wait(lambda:sum(monitor()['reserved'])==0,'Reservations did not clear')
    command(w,'hl.dispatch(hl.dsp.window.fullscreen_state({window=w,internal=0,client=0,action="set"}))')
    wait(lambda:window(app.pid)['fullscreenClient']==1,'Maximize state not restored')
    # Deliberately later than fullscreen restoration, as QML/layer-shell commits are asynchronous.
    time.sleep(.3);reserve(edge,depth,True)
    wait(lambda:sum(monitor()['reserved'])>=depth,'Late dock reservation missing')
    wait(fits,'Restored maximized window overlaps late '+edge+' dock: '+str(window(app.pid))+' '+str(monitor()['reserved']))
    # Reconfigure a visible dock without touching fullscreen or monitor layout.
    reserve(edge,depth+20,True);wait(lambda:sum(monitor()['reserved'])>=depth+20,'Dock resize not committed');wait(fits,'Visible dock resize not reflected')
    action(w,'maximize-unset');wait(lambda:window(app.pid)['fullscreenClient']==0,'Cannot restore normal window')
    time.sleep(.25);normal=window(app.pid)
    assert max(abs(a-b) for a,b in zip(normal['at']+normal['size'],[180,180,500,280]))<=2,normal
    print('PASS:',klass,edge,'late reservation, resize and original geometry',flush=True)
   action(w,'maximize-set');wait(fits,'Cannot maximize before rapid transition')
   command(w,'hl.dispatch(hl.dsp.window.fullscreen_state({window=w,internal=2,client=2,action="set"}));hl.dispatch(hl.dsp.window.fullscreen_state({window=w,internal=0,client=0,action="set"}))')
   wait(fits,'Rapid fullscreen round trip lost maximize state')
   command(w,'hl.dispatch(hl.dsp.window.fullscreen_state({window=w,internal=2,client=2,action="set"}))');time.sleep(.2)
   command(w,'hl.dispatch(hl.dsp.window.fullscreen_state({window=w,internal=0,client=1,action="set"}))')
   wait(fits,'Direct fullscreen to client maximize does not fit work area')
   print('PASS:',klass,'rapid fullscreen round trip and direct maximize',flush=True)
   action(w,'maximize-unset')
   reserve('bottom',72,True)
   ctl('eval','hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})')
   wait(lambda:abs(monitor()['scale']-1)<.01,'Cannot reset output scale')
   time.sleep(.5)
   command(w,'hl.dispatch(hl.dsp.window.resize({window=w,x=920,y=650,relative=false}));hl.dispatch(hl.dsp.window.move({window=w,x=180,y=150,relative=false}))')
   time.sleep(.5)
   def float_fits():
    win=window(app.pid);m=monitor();left,top,right,bottom=m['reserved']
    return win['at'][0]>=m['x']+left-1 and win['at'][1]-bar>=m['y']+top-1 and win['at'][0]+win['size'][0]<=m['x']+m['width']/m['scale']-right+1 and win['at'][1]+win['size'][1]<=m['y']+m['height']/m['scale']-bottom+1
   assert float_fits(),window(app.pid)
   ctl('eval','hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1.25})')
   wait(lambda:abs(monitor()['scale']-1.25)<.01,'Scale change did not apply')
   wait(float_fits,'Normal float escaped resized work area: '+str(window(app.pid)))
   print('PASS:',klass,'normal floating window fits scale-shrunken work area',flush=True)
   # A repeated layout event without a geometry change must not undo a drag.
   command(w,'hl.dispatch(hl.dsp.window.move({window=w,x=-80,y=150,relative=false}))');time.sleep(.3)
   offscreen=window(app.pid)['at']
   ctl('eval','hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1.25})');time.sleep(.3)
   assert window(app.pid)['at']==offscreen,window(app.pid)
   # Growing back also preserves an intentional partially offscreen position.
   ctl('eval','hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})');time.sleep(.4)
   assert window(app.pid)['at']==offscreen,window(app.pid)
   print('PASS:',klass,'intentional offscreen placement preserved',flush=True)
   command(w,'hl.dispatch(hl.dsp.window.resize({window=w,x=920,y=650,relative=false}));hl.dispatch(hl.dsp.window.move({window=w,x=180,y=150,relative=false}))');time.sleep(.4)
   ctl('eval','hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="200x100",scale=1.25})')
   wait(lambda:monitor()['x']==200 and monitor()['y']==100,'Output position did not apply')
   wait(float_fits,'Float escaped translated and scaled output')
   print('PASS:',klass,'translated output containment',flush=True)
   ctl('eval','hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})');time.sleep(.4)
   app.terminate();app.wait(timeout=3)
  assert not ctl('configerrors'),ctl('configerrors')
 except Exception:
  print('FAILED_WINDOW',window(app.pid) if 'app' in locals() else None,flush=True)
  for state in Path(os.environ['XDG_RUNTIME_DIR']).glob('hics-layouts-'+instance['instance']+'.json'):print('SAVED_STATE',state.read_text()[-6000:],flush=True)
  if panel:print((base/'panels.log').read_text()[-2500:])
  raise
 finally:
  for process in [panel,*apps,compositor]:
   if process and process.poll() is None:
    process.terminate()
    try:process.wait(timeout=5)
    except subprocess.TimeoutExpired:process.kill();process.wait()
