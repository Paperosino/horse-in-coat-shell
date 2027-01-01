#!/usr/bin/env python3
"""Real pointer events against the production drawer, mask and dock delegates."""
import json
import os
from pathlib import Path
import select
import shlex
import shutil
import subprocess
import tempfile
import time
from integration_support import require_wayland_session
require_wayland_session()
ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='hics-dock-pointer-') as directory:
    base = Path(directory)
    shell = base/'shell'
    shutil.copytree(ROOT/'shell', shell, ignore=shutil.ignore_patterns('plugin', 'extras', '__pycache__'))
    dock_source=shell/'modules/dock/DockContent.qml'
    probe=dock_source.read_text().replace('id: root','id: root\n    property int testCreated: 0\n    property int testClicks: 0\n    property string testKey: ""\n    property int testPresses: 0\n    property int testCancels: 0\n    property bool testDropHover: false',1)
    probe=probe.replace('!root.draggedKey ? 1 : 0','!root.draggedKey && !root.testDropHover ? 1 : 0')
    probe=probe.replace('function activate(button: int, action: var): void {','function activate(button: int, action: var): void { root.testClicks++;root.testKey=task.modelData;',1)
    probe=probe.replace('onPressed: event => { pressPoint','onPressed: event => { root.testPresses++; pressPoint',1)
    probe=probe.replace('onCanceled: root.cancelDrag()','onCanceled: { root.testCancels++; root.cancelDrag(); }',1)
    probe=probe.replace('required property string modelData','required property string modelData\n                        property int testIdentity:0',1)
    probe=probe.replace('Component.onCompleted: Qt.callLater(()=>{previousMinimized=', 'Component.onCompleted: {root.testCreated++;testIdentity=root.testCreated;Qt.callLater(()=>{previousMinimized=',1)
    probe=probe.replace('motionReady=true;})','motionReady=true;});}',1)
    probe=probe.replace('id: apps\n                search: search', 'id: apps\n                objectName:"browserFixture"\n                search: search')
    probe=probe.replace('function reportTargets(): void {','property int targetScans: 0\n    function reportTargets(): void { targetScans++;')
    probe=probe.replace('id: root','id: root; readonly property alias testScroll: taskScroll',1)
    probe=probe.replace('id: root','id: root; readonly property int closePid: (raisedInput.pressedAction?.operation === "close" ? raisedInput.pressedAction.window?.lastIpcObject?.pid : null) ?? (raisedInput.pressed ? -1 : 0)',1)
    probe=probe.replace('id: root','id: root; property int lastActionPid: 0',1)
    probe=probe.replace('Hypr.windowAction(operation, window);','root.lastActionPid = window.lastIpcObject.pid; Hypr.windowAction(operation, window);')
    # Simulate space and source loss without disturbing pointer focus.
    probe=probe.replace('id: windowPreview','id: windowPreview; property bool cramped: false; property bool noSource: false',1)
    probe=probe.replace('readonly property bool fits: width >= 120','readonly property bool fits: !cramped && width >= 120')
    probe=probe.replace('active: !!targetWindow?.wayland','active: !windowPreview.noSource && !!targetWindow?.wayland')
    probe=probe.replace('id: taskMenu', 'id: taskMenu; property bool emptyTitles: false',1)
    probe=probe.replace('(client?.title ?? "")', '(emptyTitles ? "   " : (client?.title ?? ""))')
    dock_source.write_text(probe)
    (base/'config/hics').mkdir(parents=True)
    (base/'config/hics/dock.json').write_text(json.dumps(dict(enabled=True, position='bottom', iconSize=44)))
    (base/'config/hics/shell.json').write_text(json.dumps({'dashboard':{'enabled':False},'utilities':{'enabled':False}}))
    (base/'config/hics/workspace.json').write_text(json.dumps({'clipboard': {'enabled':False}}))
    entries=base/'data/applications';entries.mkdir(parents=True)
    (entries/'fixture-dock.desktop').write_text('[Desktop Entry]\nType=Application\nName=Fixture dock application\nExec=kitty\nIcon=utilities-terminal\nStartupWMClass=org.hics.DockPointerFixture\n')
    check_overview=bool(os.environ.get("HICS_DOCK_OVERVIEW"))
    (base/'config/hics/layouts.json').write_text('{"mode":"stacking"}')
    if check_overview:
        (base/'config/hics/launcher-view.json').write_text(json.dumps(dict(layout=os.environ.get('HICS_LAUNCH_LAYOUT','minimal'))))
        path=entries/'fixture-dock.desktop'
        path.write_text(path.read_text().replace('Exec=kitty','Exec=kitty --class hics.launched sleep 30')+
                        'Actions=Extra;\n[Desktop Action Extra]\nName=Extra window\nExec=kitty --class hics.extra sleep 30\n')
    state = base/'pointer-state.json'
    control = base/'control.txt';control.write_text('')
    badge_flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','Qt6Core','Qt6DBus'],text=True))
    subprocess.run(['c++','-std=c++20','-fPIC',str(ROOT/'tests/fixtures/badge-emitter.cpp'),*badge_flags,'-o',str(base/'badge-emitter')],check=True)
    (shell/'shell.qml').write_text('''import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.Config
import qs.services
import qs.modules.drawers as Drawers
ShellRoot {
 id:root
 Drawers.ContentWindow {id:win;targetScreen:Quickshell.screens[0]}
 Component.onCompleted:{ShellState.shellRoot=root;GlobalConfig.dashboard.enabled=false;GlobalConfig.utilities.enabled=false;}
 function find(item,name,result) {
  if(item.objectName===name && item.visible)result.push(item);
  for(const child of item.children??[])find(child,name,result);
 }
 function visualInfo(button) {
  const badge=button.visual.children.find(c=>c.objectName==="dockNotificationBadge");
  const label=badge?.children.find(c=>c.objectName==="dockBadgeLabel");
  const icon=button.visual.children.find(c=>c.objectName==="dockApplicationIcon");
  return {badgeHeight:badge?.height??0,badgePoints:label?.font.pointSize??0,rasterExtent:icon?.rasterExtent??0};
 }
 function box(item) {const p=item.mapToItem(win.contentItem,0,0);return {x:p.x,y:p.y,w:item.width,h:item.height,text:item.text??""};}
 FileView {id:status;path:STATE;printErrors:false}
 FileView {path:CONTROL;watchChanges:true;printErrors:false;onFileChanged:reload();onLoaded:{
  if(text()==="private"){Presentation.hidePrivateContent=true;Presentation.begin(win.screen.name);}
  if(text()==="public")Presentation.end();
  if(text()==="cycle")DockConf.setCycleWindows(true);
  if(text()==="noPreview")DockConf.setWindowPreviews(false);
  if(text()==="allowPreview")DockConf.setWindowPreviews(true);
  if(text()==="overview")Overview.toggle();
  if(text()==="second")Overview.selectWorkspace(2);
  if(text()==="badges")badgeEmitter.running=true;
  if(text()==="badge-history")badgeNotification.running=true;
  if(text()==="badge-read")Notifs.markAllRead();
  if(text().startsWith("clipboard"))win.screenState.clipboard=true;
  const dock=ShellState.componentsFor(win.screen)?.panels?.dock;
  if(dock && text()==="emptyTitles")dock.menuSurface.emptyTitles=true;
  if(dock && text()==="realTitles")dock.menuSurface.emptyTitles=false;
  if(dock && text()==="cramped")dock.previewSurface.cramped=true;
  if(dock && text()==="spacious")dock.previewSurface.cramped=false;
  if(dock && text()==="lost")dock.previewSurface.noSource=true;
  if(dock && text()==="restored")dock.previewSurface.noSource=false;
  if(dock && text()==="last")dock.motionButtons[dock.motionButtons.length-1].forceActiveFocus(Qt.TabFocusReason);
  if(dock && text()==="first")dock.motionButtons[0].forceActiveFocus(Qt.BacktabFocusReason);
  if(dock && text()==="compact"){dock.maxWidth=64;dock.maxHeight=64;}
  if(dock && text()==="cold")dock.testDropHover=true;
  if(dock && text()==="warm")dock.testDropHover=false;
 }}
 Process {id:badgeEmitter;command:[BADGE_EMITTER]}
 Process {id:badgeNotification;command:["notify-send","-a","Fixture dock application","-h","string:desktop-entry:fixture-dock","Badge integration fixture"]}
 Timer {interval:16;running:true;repeat:true;onTriggered:{
  const dock=ShellState.componentsFor(win.screen)?.panels?.dock;
  if(!dock)return;
  let buttons=[],appsButtons=[],titles=[],clocks=[],captures=[];root.find(dock,"dockAppsButton",appsButtons);root.find(dock.previewSurface,"dockWindowCapture",captures);root.find(win.contentItem,"taskbarClock",clocks);root.find(dock,"dockTaskButton",buttons);root.find(dock,"dockWindowTitle",titles);
  const actionItems=[];root.find(dock.menuSurface,"dockApplicationAction",actionItems);
  const closeItems=[],quitItems=[];
  root.find(dock.menuSurface,"dockCloseWindow",closeItems);
  root.find(dock.menuSurface,"dockForceQuit",quitItems);
  const fallback=[];root.find(dock.previewSurface,"dockPreviewFallback",fallback);
  const browsers=[];root.find(dock,"browserFixture",browsers);
  const choice=browsers[0]?.currentItem;
  status.setText(JSON.stringify({menuReady:dock.menuSurface.progress===1,appActions:actionItems.map(item=>root.box(item)),cycle:DockConf.cycleWindows,lastActionPid:dock.lastActionPid,nextPid:dock.motionButtons[0]?.clickAction()?.window?.lastIpcObject?.pid,closePid:dock.closePid,hoverSlot:dock.motionButtons.indexOf(dock.pointerTask),offset:dock.testScroll.offset,limit:dock.testScroll.limit,menuFocus:dock.menuSurface.activeFocus,dockFocus:win.dockMenuFocus,ownsMenu:!!dock.menuTask,scans:dock.targetScans,shown:dock.visible,hidden:dock.hiddenFraction,edge:root.box(dock.parent.dockEdge),choice:choice ? root.box(choice) : null,query:browsers[0]?.search.text,overview:Overview.active,started:Overview.nativeStarted,selected:Overview.selectedWorkspace,screenSize:{w:win.width,h:win.height},key:dock.testKey,clicks:dock.testClicks,presses:dock.testPresses,cancels:dock.testCancels,dockWidth:dock.width,wavePosition:dock.wavePosition,hoverAmount:dock.hoverAmount,dockBox:root.box(dock),membraneShapes:dock.membraneShapes,membraneBounds:dock.membraneBounds,clipboard:win.screenState.clipboard,clipboardBox:root.box(ShellState.componentsFor(win.screen).panels.clipboard),listOpen:dock.listOpen,open:dock.menuOpen,warm:dock.previewWarm,hover:!!dock.hoveredWindow,preview:dock.previewSurface.visible,
   fallbackReady:fallback[0]?.status===Image.Ready,captureGeometry:captures[0]?root.box(captures[0]):null,hasContent:captures[0]?.hasContent??false,sourceSize:captures[0]?.sourceSize??null,source:!!dock.previewWindow?.wayland,previewReveal:dock.previewSurface.reveal,previewTitle:dock.previewWindow?.title??"",clocks:clocks.map(c=>root.box(c)),previewBox:root.box(dock.previewSurface),menu:root.box(dock.menuSurface),
   appsButtons:appsButtons.map(b=>Object.assign(root.box(b),{wave:b.wave,scale:b.visualScale,center:b.visual.mapToItem(win.contentItem,b.width/2,b.height/2),visual:root.box(b.visual)})),
   focusedClose:closeItems.findIndex(b=>b.keyFocused),focusedQuit:quitItems.findIndex(b=>b.keyFocused),
   buttons:buttons.map(b=>Object.assign(root.box(b),{visualInfo:root.visualInfo(b),badgeCount:b.badgeCount,key:b.modelData,identity:b.testIdentity,windowCount:b.windows.length,wave:b.wave,scale:b.visualScale,center:b.visual.mapToItem(win.contentItem,b.width/2,b.height/2),visual:root.box(b.visual)})),focusedTitle:titles.findIndex(t=>t.keyFocused),titleNames:titles.map(t=>t.text),titles:titles.map(t=>root.box(t))}));
 }}
}'''.replace('STATE',json.dumps(str(state))).replace('CONTROL',json.dumps(str(control))).replace('BADGE_EMITTER',json.dumps(str(base/'badge-emitter'))))
    fixtures = ROOT/'tests/fixtures'
    for flag,name in [('client-header','virtual-pointer.h'),('private-code','virtual-pointer-protocol.c')]:
        subprocess.run(['wayland-scanner',flag,str(fixtures/'wlr-virtual-pointer-unstable-v1.xml'),str(base/name)],check=True)
    flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','wayland-client'],text=True))
    subprocess.run(['cc',str(fixtures/'virtual-pointer.c'),str(base/'virtual-pointer-protocol.c'),'-I',str(base),*flags,'-o',str(base/'pointer')],check=True)
    config=base/'test.lua'
    config.write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n')
    (base/'home').mkdir()
    env=dict(os.environ,HOME=str(base/'home'),AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(base/'config'),
             XDG_STATE_HOME=str(base/'state'),XDG_DATA_HOME=str(base/'data'),XDG_CACHE_HOME=str(base/'cache'),
             DBUS_SYSTEM_BUS_ADDRESS='unix:path='+str(base/'absent-system'),GTK_A11Y='none',
             PIPEWIRE_REMOTE='hics-dock-absent',PULSE_SERVER='unix:'+str(base/'absent-pulse'))
    env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
    if check_overview or any(os.environ.get('HICS_DOCK_'+mode) for mode in ('CLOSE_RACE','LEFT_RACE','CYCLE')):
        native=base/'data/native'
        native.mkdir()
        for f in ['hics-bars.so','libhics-render-dispatch.so']: shutil.copy(ROOT/'build'/f,native/f)
        env['HYPRSTACK_DATA_DIR']=str(base/'data')
        config.write_text(config.read_text()+'package.path='+json.dumps(str(ROOT/'shell/assets/hyprland/config/?.lua')+';')+'..package.path\npackage.preload["scheme.current"]=function()return require("scheme.default")end\ndofile('+json.dumps(str(ROOT/'shell/assets/hyprland/layouts.lua'))+')\n')
    processes=[];pointer=None
    try:
        # Keep the whole nested desktop on one private bus without host service activation.
        busconf=base/'bus.conf'
        busconf.write_text('<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><auth>EXTERNAL</auth>'
                           '<policy context="default"><allow own="*"/><allow send_destination="*"/>'
                           '<allow receive_sender="*"/></policy></busconfig>')
        bus=subprocess.Popen(['dbus-daemon','--nofork','--print-address=1','--config-file='+str(busconf)],
                             stdout=subprocess.PIPE,text=True)
        processes.append(bus)
        env['DBUS_SESSION_BUS_ADDRESS']=bus.stdout.readline().strip()
        assert env['DBUS_SESSION_BUS_ADDRESS'],'No private session bus'
        compositor_log=(base/'compositor.log').open('w')
        compositor=subprocess.Popen(['Hyprland','--config',str(config)],env=env,stdout=compositor_log,stderr=subprocess.STDOUT);processes.append(compositor)
        instance=None
        for _ in range(80):
            instance=next((i for i in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if i['pid']==compositor.pid),None)
            if instance:break
            time.sleep(.1)
        assert instance,'Nested compositor did not start'
        env.update(WAYLAND_DISPLAY=instance['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=instance['instance'],QML_IMPORT_PATH=str(ROOT/'build/qml'),QML2_IMPORT_PATH=str(ROOT/'build/qml'),QT_QPA_PLATFORM='wayland',QSG_RHI_BACKEND='opengl',HYPRSTACK_POINTER_WIDTH='1280',HYPRSTACK_POINTER_HEIGHT='900')
        env.pop('QT_QUICK_BACKEND',None)
        env.setdefault('QS_DISABLE_DMABUF','1')  # Match hics-shell on the nested Wayland backend.
        terminal=subprocess.Popen(['kitty','--class','org.hics.DockPointerFixture','--title','Dock preview fixture','-o','background=#d02040','-o','confirm_os_window_close=0','sleep','600'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);processes.append(terminal)
        terminal2=subprocess.Popen(['kitty','--class','org.hics.DockPointerFixture','--title','Dock preview fixture B','-o','background=#d02040','-o','confirm_os_window_close=0','sleep','600'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);processes.append(terminal2)
        time.sleep(1)
        shell_log=(base/'shell.log').open('w')
        shell_process=subprocess.Popen([os.environ.get('HICS_DOCK_TEST_QS','/usr/share/hics/qs/bin/hics-qs'),'-p',str(shell)],env=env,stdout=shell_log,stderr=subprocess.STDOUT);processes.append(shell_process)
        def read():
            try:return json.loads(state.read_text())
            except (FileNotFoundError,json.JSONDecodeError):return {}
        def wait_for(check,timeout=8):
            end=time.monotonic()+timeout
            while time.monotonic()<end:
                value=read()
                if check(value):return value
                if shell_process.poll() is not None:raise AssertionError((base/'shell.log').read_text()[-6000:])
                time.sleep(.1)
            raise AssertionError(('Pointer condition timed out',read(),(base/'shell.log').read_text()[-3000:]))
        def pinned_lifecycle():
            pinned=next(button for button in read()['buttons'] if button['key']=='fixture-dock')
            (base/'config/hics/taskbar.json').write_text(json.dumps({'pinned':['fixture-dock'],'order':[]}))
            time.sleep(.3)
            terminal.kill();terminal2.kill();terminal.wait();terminal2.wait()
            print('Lifecycle clients after kill:',[(w.get('class'),w.get('pid')) for w in json.loads(subprocess.check_output(['hyprctl','-i',instance['instance'],'clients','-j']))],flush=True)
            closed=wait_for(lambda s:any(b['key']=='fixture-dock' and b['windowCount']==0 for b in s.get('buttons',[])))
            icon=next(b for b in closed['buttons'] if b['key']=='fixture-dock')
            assert icon['identity']==pinned['identity'],'Closing an app replaced its pinned dock delegate'
            restarted=subprocess.Popen(['kitty','--class','org.hics.DockPointerFixture','-o','confirm_os_window_close=0','sleep','60'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);processes.append(restarted)
            reopened=wait_for(lambda s:any(b['key']=='fixture-dock' and b['windowCount']==1 for b in s.get('buttons',[])))
            assert next(b for b in reopened['buttons'] if b['key']=='fixture-dock')['identity']==pinned['identity'],'Reopening an app replaced its pinned dock delegate'
            print('PASS: pinned app keeps one dock delegate through close and reopen',flush=True)
        wait_for(lambda s:len(s.get('buttons',[]))==1,20)
        def keyboard_sender():
            for flag,filename in [('client-header','virtual-keyboard.h'),('private-code','virtual-keyboard.c')]:
                subprocess.run(['wayland-scanner',flag,fixtures/'virtual-keyboard.xml',base/filename],check=True)
            subprocess.run(['cc',fixtures/'virtual-keyboard-stream.c',base/'virtual-keyboard.c','-I',base,'-lwayland-client','-lxkbcommon','-o',base/'keyboard'],check=True)
            keyboard=subprocess.Popen([base/'keyboard'],env=env,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
            processes.append(keyboard)
            def response(expected):
                assert select.select([keyboard.stdout],[],[],3)[0], 'Virtual keyboard timeout'
                assert keyboard.stdout.readline().strip()==expected
            response('ready')
            def keys(codes):
                for code in codes:
                    for pressed in (1,0):
                        keyboard.stdin.write(f"key {code} {pressed}\n")
                        keyboard.stdin.flush()
                        response('ok')
            return keys
        if check_overview:
            def ctl(lua):
                return subprocess.check_output(['hyprctl','-i',instance['instance'],'repl',lua],text=True).strip()
            ctl('hyprstack_layouts.desktop_state(hl.get_active_monitor(),{action="add"})')
            control.write_text('overview')
            wait_for(lambda s:s.get('started'))
            control.write_text('second')
            wait_for(lambda s:s.get('selected')==2)
            snap=read()
            pointer_env=dict(env,HYPRSTACK_POINTER_WIDTH=str(snap['screenSize']['w']),HYPRSTACK_POINTER_HEIGHT=str(snap['screenSize']['h']))
            pointer=subprocess.Popen([str(base/'pointer')],env=pointer_env,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,bufsize=1)
            assert pointer.stdout.readline().strip()=="ready"
            def command(value):
                pointer.stdin.write(value+"\n")
                pointer.stdin.flush()
                assert pointer.stdout.readline().strip()=="ok"
            def press(which,button=272):
                b=read()[which][0] if which!="choice" else read()[which]
                command(f"move {round(b['x']+b['w']/2)} {round(b['y']+b['h']/2)}")
                time.sleep(.2)
                if which!="choice":
                    c=read()[which][0]["center"]
                    command(f"move {round(c['x'])} {round(c['y'])}")
                command(f"button {button} 1")
                command(f"button {button} 0")
            press('buttons')
            wait_for(lambda s:s.get('clicks',0)>0)
            wait_for(lambda s:'hics.launched' in ctl('return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))
            scene=json.loads(ctl('return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))
            assert next(w for w in scene['windows'] if w['appId']=='hics.launched')['workspace']==2,scene
            wait_for(lambda s:len(s.get('buttons',[]))==2)
            time.sleep(.6)
            press('appsButtons')
            wait_for(lambda s:s.get('listOpen') and s.get('overview'))
            assert read()['selected']==2
            keys=keyboard_sender()
            keys([33,23,45,20,22,19,18])
            wait_for(lambda s:s.get("query")=="fixture" and s["choice"])
            time.sleep(.5)
            if os.getenv("HICS_MENU_SCREENSHOT"):
                subprocess.run(["grim",os.environ["HICS_MENU_SCREENSHOT"]],env=env,timeout=5)
            for wanted in (2,3):
                press("choice")
                wait_for(lambda s:ctl('return hyprstack_layouts.overview_snapshot("WAYLAND-1")').count("hics.launched")>=wanted)
                assert read()["overview"] and read()["listOpen"]
            keys([1])
            wait_for(lambda s:not s.get('listOpen') and s.get("overview"))
            launches=[w for w in json.loads(ctl('return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))['windows']
                      if w['appId']=='hics.launched']
            assert len(launches)==3 and all(w['workspace']==2 for w in launches),launches
            press("buttons",273)
            ready=wait_for(lambda s:s.get('open') and s.get('menuReady') and len(s.get('appActions',[]))==1)
            item=ready['appActions'][0]
            command(f"move {round(item['x']+item['w']/2)} {round(item['y']+item['h']/2)}")
            command("button 272 1")
            command("button 272 0")
            def extra_workspace():
                scene=json.loads(ctl('return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))
                return next((w['workspace'] for w in scene['windows'] if w['appId']=='hics.extra'),None)
            wait_for(lambda s:not s.get('open') and extra_workspace() is not None)
            assert extra_workspace()==2 and read()['overview'], 'Desktop action missed the selected workspace'
            print('PASS overview dock, launcher and desktop action on the selected workspace')
            raise SystemExit(0)
        # Flatpak music players commonly live in a special workspace. Their
        # unpinned running windows must remain visible and grouped in the dock.
        for process in (terminal,terminal2):
            windows=json.loads(subprocess.check_output(['hyprctl','-i',instance['instance'],'clients','-j']))
            window=next(w for w in windows if w['pid']==process.pid)
            script='local w=hl.get_window('+json.dumps('address:'+window['address'])+');hl.dispatch(hl.dsp.window.move({window=w,workspace="special:music",follow=false}))'
            subprocess.run(['hyprctl','-i',instance['instance'],'eval',script],check=True,capture_output=True)
        wait_for(lambda s:any(b.get('key')=='fixture-dock' and b.get('windowCount')==2 for b in s.get('buttons',[])))
        for process in (terminal,terminal2):
            windows=json.loads(subprocess.check_output(['hyprctl','-i',instance['instance'],'clients','-j']))
            window=next(w for w in windows if w['pid']==process.pid)
            assert window['workspace']['name']=='special:music',window
            script='local w=hl.get_window('+json.dumps('address:'+window['address'])+');hl.dispatch(hl.dsp.window.move({window=w,workspace="1",follow=false}))'
            subprocess.run(['hyprctl','-i',instance['instance'],'eval',script],check=True,capture_output=True)
        wait_for(lambda s:any(b.get('key')=='fixture-dock' and b.get('windowCount')==2 for b in s.get('buttons',[])))
        print('PASS: unpinned special-workspace windows remain grouped in dock',flush=True)
        control.write_text('badge-history')
        wait_for(lambda s:any(b.get('badgeCount')==1 for b in s.get('buttons',[])))
        control.write_text('private')
        wait_for(lambda s:any(b.get('key')=='fixture-dock' and b.get('badgeCount')==0 for b in s.get('buttons',[])))
        control.write_text('public')
        wait_for(lambda s:any(b.get('key')=='fixture-dock' and b.get('badgeCount')==1 for b in s.get('buttons',[])))
        control.write_text('badges')
        wait_for(lambda s:any(b.get('badgeCount')==12 for b in s.get('buttons',[])))
        wait_for(lambda s:any(b.get('badgeCount')==120 for b in s.get('buttons',[])))
        subprocess.run(['grim',str(Path('/tmp/hics-dock-badges.png'))],env=env,check=True,capture_output=True)
        wait_for(lambda s:any(b.get('badgeCount')==0 for b in s.get('buttons',[])))
        wait_for(lambda s:any(b.get('badgeCount')==1 for b in s.get('buttons',[])))
        control.write_text('badge-read')
        wait_for(lambda s:all(b.get('badgeCount')==0 for b in s.get('buttons',[])))
        print('PASS: application counts override history, hide explicitly, and clear on sender exit; reading history clears fallback',flush=True)
        if os.environ.get('HICS_DOCK_LIFECYCLE_ONLY'):
            pinned_lifecycle();raise SystemExit(0)
        measured=[]
        for size in (32,44,64):
            prefs=json.loads((base/'config/hics/dock.json').read_text());prefs['iconSize']=size
            (base/'config/hics/dock.json').write_text(json.dumps(prefs))
            value=wait_for(lambda s:bool(s.get('buttons')) and abs(s['buttons'][0]['w']-size)<.1)
            measured.append(value['buttons'][0]['visualInfo'])
        assert abs(measured[2]['badgeHeight']/measured[0]['badgeHeight']-2)<.01,measured
        assert abs(measured[2]['badgePoints']/measured[0]['badgePoints']-2)<.01,measured
        prefs['iconSize']=44;(base/'config/hics/dock.json').write_text(json.dumps(prefs))
        wait_for(lambda s:abs(s['buttons'][0]['w']-44)<.1)
        print('PASS: badge geometry and fractional text scale with dock icon size',flush=True)
        time.sleep(1.5)
        snapshot=read()
        snapshot_extent=snapshot["screenSize"]
        pointer_env=dict(env,HYPRSTACK_POINTER_WIDTH=str(snapshot['screenSize']['w']),HYPRSTACK_POINTER_HEIGHT=str(snapshot['screenSize']['h']))
        pointer=subprocess.Popen([str(base/'pointer')],env=pointer_env,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,bufsize=1)
        assert pointer.stdout.readline().strip()=='ready'
        def send(op,x,y):
            # The nested output can be resized after the virtual pointer is created.
            if op=="move":
                current=wait_for(lambda s:s.get("screenSize",{}).get("w") and s["screenSize"].get("h"))["screenSize"]
                x*=snapshot_extent["w"]/current["w"]
                y*=snapshot_extent["h"]/current["h"]
            pointer.stdin.write(f'{op} {round(x)} {round(y)}\n');pointer.stdin.flush();assert pointer.stdout.readline().strip()=='ok';time.sleep(.1)
        def click(x,y,button=272):send('move',x,y);send('button',button,1);send('button',button,0)
        if os.environ.get('HICS_DOCK_CYCLE'):
            pids={terminal.pid,terminal2.pid}
            def active():
                return json.loads(subprocess.check_output(['hyprctl','-i',instance['instance'],'activewindow','-j'])).get('pid')
            subprocess.run(['hyprctl','-i',instance['instance'],'eval',
                            f'hl.dispatch(hl.dsp.focus({{window=hl.get_window("pid:{terminal.pid}")}}))'],
                           check=True,capture_output=True)
            current=wait_for(lambda s:active()==terminal.pid and s.get('nextPid')==terminal.pid)['nextPid']
            control.write_text('cycle')
            wait_for(lambda s:s.get('cycle') and s.get('nextPid') in pids-{current})
            for _ in range(4):
                destination=next(iter(pids-{current}))
                center=read()['buttons'][0]['center']
                click(center['x'],center['y'])
                wait_for(lambda s:s.get('nextPid')==current and active()==destination)
                current=destination
            assert json.loads((base/'config/hics/dock.json').read_text())['cycleWindows']
            print('PASS: opt-in dock cycling alternates clients without minimizing them',flush=True)
            raise SystemExit(0)
        if os.environ.get('HICS_DOCK_LEFT_RACE'):
            button=read()['buttons'][0]
            send('move',button['x']+button['w']/2,button['y']+button['h']/2)
            center=wait_for(lambda s:s.get('hoverSlot')==0 and s.get('nextPid'))['buttons'][0]['center']
            send('move',center['x'],center['y'])
            send('button',272,1)
            pressed=wait_for(lambda s:s.get('closePid')==-1 and s.get('nextPid'))
            victim,other=(terminal,terminal2) if pressed['nextPid']==terminal.pid else (terminal2,terminal)
            victim.terminate()
            victim.wait(timeout=4)
            wait_for(lambda s:s.get('nextPid')==other.pid and s['buttons'][0]['windowCount']==1)
            send('button',272,0)
            released=wait_for(lambda s:s.get('closePid')==0)
            assert not released['lastActionPid'],'Release activated or minimized the surviving client'
            center=released['buttons'][0]['center']
            click(center['x'],center['y'])
            wait_for(lambda s:s.get('lastActionPid')==other.pid)
            print('PASS: stale left release ignored, fresh click reaches the remaining window',flush=True)
            raise SystemExit(0)
        if os.environ.get('HICS_DOCK_CLOSE_RACE'):
            button=next(b for b in read()['buttons'] if b['key']=='fixture-dock')
            send('move',button['x']+button['w']/2,button['y']+button['h']/2)
            time.sleep(.65)
            center=read()['buttons'][0]['center']
            send('move',center['x'],center['y'])
            send('button',274,1)
            pid=wait_for(lambda s:s.get('closePid') in (terminal.pid,terminal2.pid))['closePid']
            victim,other=(terminal,terminal2) if terminal.pid==pid else (terminal2,terminal)
            victim.terminate()
            victim.wait(timeout=4)
            wait_for(lambda s:any(b['key']=='fixture-dock' and b['windowCount']==1 for b in s['buttons']))
            send('button',274,0)
            time.sleep(.5)
            assert other.poll() is None,'Middle release closed the surviving client'
            center=read()['buttons'][0]['center']
            click(center['x'],center['y'],274)
            other.wait(timeout=4)
            print('PASS: stale middle release ignored, fresh middle click closes the remaining client',flush=True)
            raise SystemExit(0)
        if os.environ.get('HICS_DOCK_SCROLL'):
            control.write_text('compact')
            for side,axis in [('bottom','x'),('left','y')]:
                prefs.update(position=side,animations=True)
                (base/'config/hics/dock.json').write_text(json.dumps(prefs))
                size='w' if axis=='x' else 'h'
                wait_for(lambda s:s.get('limit',0)>0 and s['dockBox'][size]==64)
                time.sleep(.6)
                data=read()
                box=data['dockBox']
                button=next(b for b in data['buttons']+data['appsButtons']
                            if 0 < b[axis]+b[size]/2-box[axis] < box[size])
                send('move',button['x']+button['w']/2,button['y']+button['h']/2)
                before=wait_for(lambda s:s.get('hoverSlot',-1)>=0)['hoverSlot']
                for _ in range(5):send("wheel",1,1)
                wait_for(lambda s:s.get('offset',0)>40)
                time.sleep(.45)
                current=read()
                assert current['hoverSlot']>=0 and current['hoverSlot']!=before,(side,before,current['hoverSlot'],current['offset'])
                for _ in range(5):send("wheel",1,-1)
                wait_for(lambda s:s.get('offset')==0 and s.get('hoverSlot')==before)
                print('PASS: horizontal wheel scrolls overflowing dock',side,flush=True)
                control.write_text('last')
                wait_for(lambda s:s.get('offset',0)>40)
                control.write_text('first')
                wait_for(lambda s:s.get('offset',100)<=10)
                print('PASS: focus reveals icons at both ends',side,flush=True)
            raise SystemExit(0)
        send('move',450,350)
        (base/'config/hics/dock.json').write_text(json.dumps(dict(enabled=True,autoHide=True,position='bottom',iconSize=44)))
        edge=wait_for(lambda s:not s['shown'])['edge']
        send('move',edge['x']+edge['w']/2,edge['y']+edge['h']/2)
        wait_for(lambda s:s['shown'] and s['hidden']==0)
        send('move',450,350)
        wait_for(lambda s:not s['shown'])
        (base/'config/hics/dock.json').write_text(json.dumps(dict(enabled=True,position='bottom',iconSize=44)))
        wait_for(lambda s:s['shown'] and s['hidden']==0)
        print("PASS: dock hides, reveals at its edge and hides again",flush=True)
        initial=read();button=initial['buttons'][0];base_width=initial['dockWidth']
        send('move',button['x']+button['w']/2,button['y']+button['h']/2)
        early=read()
        assert early["hoverAmount"]>.15,("Hover response delayed beyond 100 ms",early)
        assert early["buttons"][0]["wave"]>.1,("Icon response delayed beyond 100 ms",early)
        time.sleep(.55)
        raised=read()
        assert raised['hoverAmount']>.8,('Dock hover field never activated',raised)
        assert raised['buttons'][0]['visual']['y'] < raised['buttons'][0]['y']-15,('Icon did not lift',raised)
        assert raised['buttons'][0]['visualInfo']['rasterExtent']==button['visualInfo']['rasterExtent'],'Hover reloaded the icon texture'
        assert abs(raised['dockWidth']-base_width)<1,'Hover changed dock width'
        time.sleep(.65)
        before=read()['scans']
        time.sleep(.55)
        after=read()['scans']
        assert before>initial['scans'] and after-before<=1,(initial['scans'],before,after)
        print('PASS: settled hover target scans in 550 ms:',after-before,flush=True)
        def assert_membrane(snapshot):
            for button in snapshot['buttons']+snapshot.get('appsButtons',[]):
                if button['wave']<.03:continue
                cx=button['center']['x']-snapshot['dockBox']['x']
                cy=button['center']['y']-snapshot['dockBox']['y']
                hw=button['w']*button['scale']/2
                hh=button['h']*button['scale']/2
                assert any(s['x']<=cx-hw+.1 and s['y']<=cy-hh+.1 and s['x']+s['w']>=cx+hw-.1 and s['y']+s['h']>=cy+hh-.1 for s in snapshot['membraneShapes']),('Animated icon escaped membrane',snapshot)
        assert_membrane(early)
        assert_membrane(raised)
        # Move off the icon centre: the lobe must remain centred on the icon,
        # including the spring's return after the pointer has already left.
        send('move',button['x']+button['w']*.8,button['y']+button['h']/2)
        assert_membrane(read())
        image=base/'membrane.png';subprocess.run(['grim',str(image)],env=env,check=True,capture_output=True)
        shutil.copy2(image,'/tmp/hics-dock-membrane.png')
        send('move',100,300);assert_membrane(read());time.sleep(.8)
        assert read()['hoverAmount']<.02,'Dock membrane did not settle after pointer exit'
        print('PASS: continuous hover raises the icon and membrane without changing dock width',flush=True)
        for attempt in range(2):
            control.write_text('clipboard'+str(attempt))
            snapshot=wait_for(lambda s:s.get('clipboard'))
            time.sleep(.7)
            box=read()['clipboardBox']
            click(box['x']+20,box['y']+20)
            assert read()['clipboard'],'Click inside clipboard incorrectly dismissed it'
            if attempt == 0:
                click(30,300)
            else:
                clock=read()['clocks'][0]
                click(clock['x']+clock['w']/2,clock['y']+clock['h']/2)
            wait_for(lambda s:not s.get('clipboard'))
        print('PASS: clipboard keeps inside clicks and closes on client and panel outside clicks',flush=True)
        def open_menu():
            button=read()['buttons'][0];click(button['x']+button['w']/2,button['y']+button['h']/2,273)
            wait_for(lambda s:s.get('open') and len(s.get('titles',[]))==2)
            time.sleep(.7)
            return read()
        if os.environ.get('HICS_DOCK_MENU_KEYS'):
            keys=keyboard_sender()
            open_menu()
            wait_for(lambda s:s.get('dockFocus') and s.get('menuFocus'))
            click(50,350)
            wait_for(lambda s:not s.get('open') and s.get('dockFocus') is False)
            open_menu()
            for code,index in ((108,0),(108,1),(108,0),(103,1),(102,0),(107,1),(15,-1)):
                keys([code])
                wait_for(lambda s:s.get('open') and s.get('focusedTitle')==index,3)
            keys([102])
            selected=wait_for(lambda s:s.get('focusedTitle')==0)
            wait_for(lambda s:s.get('hasContent') and s.get('previewTitle')==selected['titleNames'][0],4)
            keys([107])
            wait_for(lambda s:s.get('previewTitle')==selected['titleNames'][1],.9)
            keys([102])
            wait_for(lambda s:s.get('previewTitle')==selected['titleNames'][0],.9)
            control.write_text('private')
            hidden=wait_for(lambda s:s.get('open') and not s.get('captureGeometry') and not s.get('preview'),3)
            assert hidden['titleNames'] in (['Window 1','Window 2'],['Окно 1','Окно 2']),hidden['titleNames']
            control.write_text('public')
            wait_for(lambda s:s.get('titleNames')==selected['titleNames'],3)
            wait_for(lambda s:s.get('hasContent') and s.get('previewTitle')==selected['titleNames'][0],4)
            for code,field in ((106,'focusedClose'),(106,'focusedQuit'),(106,'focusedQuit'),
                               (105,'focusedClose'),(105,'focusedTitle'),(105,'focusedTitle'),(106,'focusedClose')):
                keys([code])
                wait_for(lambda s:s.get(field)==0 and s.get('previewTitle')==selected['titleNames'][0],2)
            if os.getenv("HICS_MENU_SCREENSHOT"):
                subprocess.run(["grim",os.environ["HICS_MENU_SCREENSHOT"]],env=env,check=True,timeout=5)
            keys([103])
            wait_for(lambda s:s.get('focusedTitle')==1 and s.get('previewTitle')==selected['titleNames'][1],2)
            keys([106,108])
            wait_for(lambda s:s.get('focusedTitle')==0 and s.get('previewTitle')==selected['titleNames'][0],2)
            print('PASS: dock horizontal action navigation and vertical movement from actions',flush=True)
            keys([107])
            wait_for(lambda s:s.get('hasContent') and s.get('previewTitle')==selected['titleNames'][1],4)
            keys([102])
            wait_for(lambda s:s.get('previewTitle')==selected['titleNames'][0],.9)
            print('PASS: private dock labels, capture release and restored previews',flush=True)
            victim=terminal2 if selected['titleNames'][0].endswith(' B') else terminal
            keys([15]) # Close, adjacent to the first title.
            wait_for(lambda s:s.get('focusedTitle')==-1 and s.get('menuFocus'))
            victim.terminate()
            wait_for(lambda s:s.get('open') and len(s.get('titles',[]))==1)
            wait_for(lambda s:s.get('focusedTitle')==0 and s.get('hasContent') and s.get('previewTitle')==selected['titleNames'][1],4)
            print('PASS: disappearing selected window focuses and previews its neighbour without carrying over Close',flush=True)
            keys([1])
            wait_for(lambda s:not s.get('open'))
            wait_for(lambda s:not s.get('ownsMenu') and not s.get('titles'),3)
            for i in range(11):
                processes.append(subprocess.Popen(['kitty','--class','org.hics.DockPointerFixture','--title',f'Page {i}',
                    '-o','confirm_os_window_close=0','sleep','60'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL))
            wait_for(lambda s:len(json.loads(subprocess.check_output(['hyprctl','-i',instance['instance'],'clients','-j'])))==12,15)
            button=read()['buttons'][0]
            click(button['x']+button['w']/2,button['y']+button['h']/2,273)
            wait_for(lambda s:s.get('open') and len(s.get('titles',[]))==12 and s.get('menuFocus') and s.get('dockFocus'))
            keys([102])
            wait_for(lambda s:s.get('focusedTitle')==0)
            keys([109])
            wait_for(lambda s:1<s.get('focusedTitle',-1)<11)
            keys([104])
            wait_for(lambda s:s.get('focusedTitle')==0)
            for _ in range(5):
                keys([107,109])
                wait_for(lambda s:s.get('focusedTitle')==11)
                keys([102,104])
                wait_for(lambda s:s.get('focusedTitle')==0)
            keys([1])
            wait_for(lambda s:not s.get('ownsMenu') and not s.get('titles'))
            wait_for(lambda s:s.get('dockFocus') is False and not s.get('menuFocus'))
            print('PASS: dock menu paging, boundary clamp and delegate cleanup',flush=True)
            print('PASS: dock window arrows, wrap, Home, End, Tab and Escape')
            raise SystemExit(0)
        if os.environ.get('HICS_DOCK_MENU_LIFETIME'):
            menu=open_menu()
            title=menu['titles'][0]
            send('move',title['x']+30,title['y']+title['h']/2)
            wait_for(lambda s:s.get('hasContent'),4)
            control.write_text('emptyTitles')
            wait_for(lambda s:s.get('titleNames') in (['Window 1','Window 2'],['Окно 1','Окно 2']),3)
            control.write_text('realTitles')
            wait_for(lambda s:s.get('titleNames')==menu['titleNames'] and s.get('hasContent'),3)
            print('PASS: blank window titles get numbered labels and update in place',flush=True)
            control.write_text('cramped')
            wait_for(lambda s:s.get('previewReveal')==0 and not s.get('captureGeometry'),3)
            control.write_text('spacious')
            wait_for(lambda s:s.get('hasContent'),4)
            print('PASS: capture resumes when space returns without pointer motion',flush=True)
            control.write_text('lost')
            wait_for(lambda s:not s.get('captureGeometry') and s.get('fallbackReady'),3)
            control.write_text('restored')
            wait_for(lambda s:s.get('hasContent') and not s.get('fallbackReady'),4)
            print('PASS: missing capture source shows an icon until frames resume',flush=True)
            control.write_text('noPreview')
            wait_for(lambda s:s.get('open') and not s.get('preview') and not s.get('captureGeometry'))
            assert not json.loads((base/'config/hics/dock.json').read_text())['windowPreviews']
            title=read()['titles'][1]
            send('move',title['x']+30,title['y']+title['h']/2)
            time.sleep(1.3)
            assert not read()['captureGeometry'] and not read()['preview']
            control.write_text('allowPreview')
            wait_for(lambda s:json.loads((base/'config/hics/dock.json').read_text())['windowPreviews'])
            terminal.terminate();terminal2.terminate()
            wait_for(lambda s:s.get('open') is False and not s.get('buttons'))
            print('PASS: disabling previews releases capture and last client exit closes the menu')
            raise SystemExit(0)
        # Exercise the same private workspace and state used by layouts.lua.
        records = {}
        runtime = Path(env['XDG_RUNTIME_DIR']) / ('hics-layouts-'+instance['instance']+'.json')
        for w in json.loads(subprocess.check_output(['hyprctl','-i',instance['instance'],'clients','-j'])):
            if w['pid'] not in (terminal.pid, terminal2.pid): continue
            records[w['address']] = {'minimized':{'monitor':'WAYLAND-1'}}
        runtime.write_text(json.dumps({'windows':records}))
        for addr in records:
            script='hl.dispatch(hl.dsp.window.move({window=hl.get_window('+json.dumps('address:'+addr)+'),workspace="special:hyprstack-minimized-WAYLAND-1",follow=false}))'
            subprocess.run(['hyprctl','-i',instance['instance'],'eval',script],check=True,capture_output=True)
        menu=open_menu();title=menu['titles'][0];send('move',title['x']+30,title['y']+title['h']/2)
        time.sleep(.3);assert not read()['preview'],'Preview appeared before the one-second hover delay'
        snapshot=wait_for(lambda s:s.get('preview') and 0<s.get('previewReveal',0)<1,3)
        print('PASS: preview content and shared blob reveal through intermediate animation states',flush=True)
        assert snapshot['source'],'Preview has no toplevel capture source'
        from PIL import Image
        def preview_presented(s):
            # The spring overshoots 1 before the compositor presents the captured frame.
            if not s.get('hasContent') or s.get('previewReveal') != 1: return False
            image=base/'preview.png'
            subprocess.run(['grim',str(image)],env=env,check=True,capture_output=True)
            box=s['captureGeometry']
            with Image.open(image) as frame:
                crop=frame.convert('RGB').crop((round(box['x']),round(box['y']),round(box['x']+box['w']),round(box['y']+box['h'])))
            crop=crop.crop((round(crop.width*.15),round(crop.height*.15),round(crop.width*.85),round(crop.height*.85)))
            return sum(count for count,(r,g,b) in crop.getcolors(crop.width*crop.height) if r>130 and g<75 and 30<b<110)>1000
        snapshot=wait_for(preview_presented,4)
        print('PASS: real hover opens a captured window preview after one second',flush=True)
        title=read()['titles'][1]
        send('move',title['x']+30,title['y']+title['h']/2)
        wait_for(lambda s:s.get('previewTitle')==title['text'],.7)
        print('PASS: moving to another real window title switches the preview immediately',flush=True)
        for addr in records:
            script='hl.dispatch(hl.dsp.window.move({window=hl.get_window('+json.dumps('address:'+addr)+'),workspace="1",follow=false}))'
            subprocess.run(['hyprctl','-i',instance['instance'],'eval',script],check=True,capture_output=True)
        runtime.write_text('{"windows":{}}')
        runtime.unlink(missing_ok=True)
        click(100,300)
        wait_for(lambda s:s.get('open') is False,3)
        print('PASS: clicking the application outside the menu dismisses the dock popup',flush=True)
        open_menu();click(12,12);wait_for(lambda s:s.get('open') is False,3)
        print('PASS: clicking shell chrome outside the menu dismisses the dock popup',flush=True)
        snapshot=open_menu();clock=snapshot['clocks'][0]
        click(clock['x']+clock['w']/2,clock['y']+clock['h']/2)
        wait_for(lambda s:s.get('open') is False,3)
        print('PASS: clicking another panel control dismisses the dock popup',flush=True)
        click(12,300) # Dismiss the clock popout before testing the top dock.
        for side in ('top','left','right','bottom'):
            (base/'config/hics/dock.json').write_text(json.dumps(dict(enabled=True,position=side,iconSize=44)))
            send('move',100,300);time.sleep(1)
            button=read()['buttons'][0]
            send('move',button['x']+button['w']/2,button['y']+button['h']/2);time.sleep(.7)
            current=read();button=current['buttons'][0];visual=button['visual']
            delta=(visual['x']-button['x']) if side in ('left','right') else (visual['y']-button['y'])
            assert_membrane(current)
            assert current['hoverAmount']>.8 and (delta>15 if side in ('left','top') else delta< -15),(side,current)
            # Click the raised half of the actual icon, beyond the old unscaled
            # lift hitbox. Its original dock slot must stay clickable as well.
            cx=button['center']['x'];cy=button['center']['y']
            offset=button['w']*button['scale']*.3
            px=cx+(offset if side=='left' else -offset if side=='right' else 0)
            py=cy+(offset if side=='top' else -offset if side=='bottom' else 0)
            prior=read();click(px,py)
            delivered=read()
            assert delivered['clicks']==prior['clicks']+1,('Left click on visible icon was lost',side,prior,delivered)
            click(px,py,273)
            wait_for(lambda s:s.get('open'),3)
            click(12,180);wait_for(lambda s:not s.get('open'),3)
            button=read()['buttons'][0]
            click(button['x']+button['w']/2,button['y']+button['h']/2,273)
            wait_for(lambda s:s.get('open'),3)
            click(12,180);wait_for(lambda s:not s.get('open'),3)
        print('PASS: all four positions accept clicks on raised icon edges and original dock slots',flush=True)
        for side in ('bottom','top','left','right'):
            for menu_position in ('start','end'):
                (base/'config/hics/dock.json').write_text(json.dumps(dict(enabled=True,position=side,iconSize=44,menuButtonPosition=menu_position)))
                send('move',100,300);time.sleep(1)
                snapshot=wait_for(lambda s:len(s.get('appsButtons',[]))==1)
                button=snapshot['appsButtons'][0]
                send('move',button['x']+button['w']/2,button['y']+button['h']/2);time.sleep(.65)
                current=read();button=current['appsButtons'][0];assert button['wave']>.8,(side,menu_position,current)
                assert_membrane(current)
                visual=button['visual'];delta=(visual['x']-button['x']) if side in ('left','right') else (visual['y']-button['y'])
                assert delta>15 if side in ('left','top') else delta< -15,(side,menu_position,current)
                offset=button['w']*button['scale']*.3
                px=button['center']['x']+(offset if side=='left' else -offset if side=='right' else 0)
                py=button['center']['y']+(offset if side=='top' else -offset if side=='bottom' else 0)
                if side=='top' and menu_position=='end':
                    send('move',px,py);send('button',272,1)
                    control.write_text('cold');wait_for(lambda s:s.get('hoverAmount',1)<.01,3)
                    send('button',272,0)
                    wait_for(lambda s:s.get('listOpen'),3)
                    control.write_text('warm')
                else:click(px,py);wait_for(lambda s:s.get('listOpen'),3)
                button=read()['appsButtons'][0]
                click(button['x']+button['w']/2,button['y']+button['h']/2)
                wait_for(lambda s:not s.get('listOpen'),3)
        print('PASS: apps button lifts with the membrane and accepts raised-edge clicks at both ends on all four sides',flush=True)
        (base/'config/hics/dock.json').write_text(json.dumps(dict(enabled=True,position='bottom',iconSize=44,spread=120)))
        for i in range(4):
            processes.append(subprocess.Popen(['kitty','--class',f'org.hics.MembraneFixture{i}','-o','confirm_os_window_close=0','sleep','600'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL))
        wait_for(lambda s:len(s.get('buttons',[]))==5)
        time.sleep(.8)
        buttons=read()['buttons'];target=buttons[2]
        send('move',target['x']+target['w']/2,target['y']+target['h']/2)
        time.sleep(.4);many=read();assert_membrane(many)
        assert len(many['membraneShapes'])>=3,('Neighbouring icons have no membrane',many)
        target=many['buttons'][2]
        click(target['center']['x'],target['center']['y'])
        delivered=read()
        assert delivered['clicks']==many['clicks']+1 and delivered['key']==target['key'],('Left click on the middle raised icon missed its application',many,delivered)
        # Sample every quadrant of neighbouring icons. Dispatch must be to
        # the icon under the pointer, not the last overlapping delegate.
        for target_key in [b['key'] for b in many['buttons'][:4]]:
            for fx,fy in ((.2,.2),(.8,.2),(.2,.8),(.8,.8),(.5,.5)):
                target=next(b for b in read()['buttons'] if b['key']==target_key)
                send('move',target['x']+target['w']/2,target['y']+target['h']/2);time.sleep(.25)
                target=next(b for b in read()['buttons'] if b['key']==target_key)
                x=target['center']['x']+(fx-.5)*target['w']*target['scale']
                y=target['center']['y']+(fy-.5)*target['h']*target['scale']
                prior=read();click(x,y);delivered=read()
                assert delivered['clicks']==prior['clicks']+1 and delivered['key']==target_key,('An icon quadrant missed its task',target_key,fx,fy,prior,delivered)
        target=read()['buttons'][2]
        send('move',target['x']+target['w']/2,target['y']+target['h']/2);time.sleep(.4)
        target=read()['buttons'][2];x=target['center']['x'];y=target['center']['y']-target['w']*target['scale']*.3
        send('move',x,y);before=read()['clicks'];send('button',272,1)
        control.write_text('cold');wait_for(lambda s:s.get('hoverAmount',1)<.01,3)
        send('button',272,0)
        assert read()['clicks']==before+1,'An animation changed the hitbox while a task was pressed'
        control.write_text('warm');time.sleep(.3)
        print('PASS: neighbouring icon quadrants and held clicks survive animation changes',flush=True)
        target=buttons[3]
        send('move',target['x']+target['w']/2,target['y']+target['h']/2)
        assert_membrane(read())
        send('move',100,300);assert_membrane(read())
        print('PASS: the shared membrane contains neighbouring icons during pointer travel and spring return',flush=True)
        pinned_lifecycle()

        (base/'config/hics/dock.json').write_text(json.dumps(dict(enabled=True,position='bottom',iconSize=44,animations=False)))
        time.sleep(.7);current=read();assert all(abs(b['visual']['y']-b['y'])<.5 for b in current['buttons']+current.get('appsButtons',[])),current
        print('PASS: disabling dock animations immediately settles the membrane',flush=True)
        output=(base/'shell.log').read_text()
        assert not any(error in output for error in ('TypeError:', 'ReferenceError:', 'Unable to assign', 'Binding loop')),output[-6000:]
    except Exception:
        for log in base.glob('*.log'):print(log.name,log.read_text(errors='replace')[-6000:])
        raise
    finally:
        if pointer:
            pointer.stdin.close();pointer.wait(timeout=3)
        for process in reversed(processes):
            if process.poll() is None:
                process.terminate()
                try:process.wait(timeout=5)
                except subprocess.TimeoutExpired:process.kill();process.wait()
