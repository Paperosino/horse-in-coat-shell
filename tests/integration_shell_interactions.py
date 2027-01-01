#!/usr/bin/env python3
"""Native titlebar, drawer keyboard/modal input and file drag on private data."""
import json, os, sys, shlex, shutil, subprocess, tempfile, time
from pathlib import Path
from integration_support import require_wayland_session, resize_nested_compositor, snapshot_qml_runtime

require_wayland_session()
ROOT=Path(__file__).resolve().parents[1]
QS='/usr/share/hics/qs/bin/hics-qs'
base=Path(tempfile.mkdtemp(prefix='h-' if os.environ.get('HICS_TEST_PANEL_LAUNCH') else 'hics-shell-interactions-'))
print('Test profile:',base,flush=True)
processes=[]
def wait(check,description,timeout=12):
    deadline=time.monotonic()+timeout
    while time.monotonic()<deadline:
        value=check()
        if value:return value
        time.sleep(.04)
    raise AssertionError(description() if callable(description) else description)

try:
    shell=base/'shell';shutil.copytree(ROOT/'shell',shell,ignore=shutil.ignore_patterns('plugin','extras','__pycache__'))
    if os.environ.get('HICS_TEST_CALENDAR') or os.environ.get('HICS_TEST_RESUME'):
        clock=shell/'services/Time.qml'
        clock.write_text(clock.read_text().replace('readonly property date date: clock.date',
            'property date date: new Date(2026, 11, 19, 23, 59)'))
    if os.environ.get('HICS_TEST_RESUME'):
        brightness=shell/'services/Brightness.qml'
        brightness.write_text(brightness.read_text()
            .replace('return /^(eDP|LVDS|DSI)-/.test(name);','return true;')
            .replace('PlatformResources.backlight()', '({device:"test",value:0.72})')
            .replace('PlatformResources.hasExecutable("brightnessctl")','true'))
        weather=shell/'services/Weather.qml'
        weather.write_text(weather.read_text().replace('function reload(): void {',
            'property int requests: 0\n    function reload(): void { if (GlobalConfig.services.weatherEnabled) requests++; }\n    function offlineReload(): void {'))
    if os.environ.get('HICS_TEST_OVERVIEW_ROWS'):
        service=shell/'services/Overview.qml'
        service.write_text(service.read_text().replace('        windowCache = Layout.sceneWindows', '        const priorCache = windowCache;\n        windowCache = Layout.sceneWindows').replace('        const palette = Colours.palette;', '        if (windowCache === priorCache) console.log("overview-cache-hit");\n        const palette = Colours.palette;'))
    if os.environ.get('HICS_TEST_TRACE_DRAG'):
        path=shell/'modules/dock/DockContent.qml';source=path.read_text()
        source=source.replace('function updatePoint(p: point): void {','function updatePoint(p: point): void { console.log("DRAG_POINT",p.x,p.y);')
        source=source.replace('if(!root||!fileDrag||!success||!fileDrag.containsDrag||fileDrag.generation!==current)return;','console.log("DRAG_CURSOR",success,text,fileDrag.generation,current);if(!root||!fileDrag||!success||!fileDrag.containsDrag||fileDrag.generation!==current)return;')
        path.write_text(source)
    for name in ('home','config/hics','data/native','user-data/applications','cache','state'):(base/name).mkdir(parents=True)
    history=base/'state/hics/workspace/clipboard'
    history.mkdir(parents=True)
    entries=[]
    for i,text in enumerate(["<b>Example</b>", "hics shell sessionHealth ready", "Project notes"]):
        identity=str(i+1).zfill(64)
        (history/identity).write_text(text)
        entries.append(dict(id=identity,timestamp=int(time.time()),mime="text/plain",text=text,isBinary=False,application="Editor",pinned=i==2))
    if any(os.environ.get(key) for key in ('HICS_TEST_SWITCH_GRID','HICS_TEST_SNAP_CLOSE','HICS_TEST_SNAP_SCREEN')):
        for name,loader in [('WindowSwitcher','previewLoader'),('SnapAssist','preview')]:
            path=shell/f'modules/switcher/{name}.qml'
            source=path.read_text().replace('id: card\n',f"""id: card
                readonly property int capturing: !{loader}.item ? 0 : {loader}.item.hasContent ? 2 : 1
                readonly property string caption: testCaption.text
""",1)
            label=next(line for line in source.splitlines() if 'Tr.tr("Window %1")' in line)
            source=source.replace(label,label.replace('text:', 'id: testCaption; text:'),1)
            if name=='WindowSwitcher':
                source=source.replace('Scope {','Scope {\nreadonly property alias testCards: cards',1)
            if os.environ.get('HICS_TEST_EMPTY_CAPTURE'):
                # Only the second loader instance gets a valid source on the first card.
                source=source.replace('captureSource: card.modelData?.wayland ?? null',
                    f'captureSource: card.index === 0 && !firstRetry ? null : card.modelData?.wayland ?? null\n'
                    f'property bool firstRetry: false\nComponent.onCompleted: firstRetry = {loader}.retried')
            path.write_text(source)
    if os.environ.get('HICS_TEST_SNAP_CLOSE'):
        picker=shell/'modules/switcher/SnapAssist.qml'
        picker.write_text(picker.read_text().replace('id: card\n','id: card\n                    Component.onCompleted: console.log("snap-card-created")\n',1))
    if os.environ.get('HICS_TEST_SWITCH_GRID'):
        switcher=shell/'modules/switcher/WindowSwitcher.qml'
        switcher.write_text(switcher.read_text().replace('id: card\n', 'id: card\n                                Component.onCompleted: console.log("switch-card-created")\n', 1))
    if os.environ.get('HICS_TEST_PANEL_TASKS') or os.environ.get('HICS_TEST_PANEL_FOCUS'):
        tasks=shell/'modules/bar/components/Tasks.qml'
        marker='                    property bool popupOpen'
        tasks.write_text(tasks.read_text().replace(marker, '''
                    readonly property alias menuViewport: menuView
                    readonly property alias menuRows: menuRows.count
                    function firstLabel() { return menuRows.itemAt(0)?.children[0]?.text ?? ""; }
                    function focusedIndex() {
                        for(let i=0;i<menuRows.count;i++) if(menuRows.itemAt(i)?.activeFocus) return i;
                        return -1;
                    }
''' + marker, 1))
    if os.environ.get('HICS_TEST_PANEL_PREVIEW'):
        if os.environ.get('HICS_TEST_NARROW_STRIP'):
            preview=shell/'modules/bar/popouts/TaskPreview.qml'
            marker='readonly property real availableWidth:'
            preview.write_text(preview.read_text().replace(marker,marker+' 210 // '))
        if os.environ.get('HICS_TEST_EMPTY_CAPTURE'):
            preview=shell/'modules/bar/popouts/TaskPreview.qml'
            source=preview.read_text().replace('id: card\n','id: card\n                    property int attempts: 0\n',1)
            marker='captureSource: card.modelData?.wayland ?? null'
            assert source.count(marker)==1
            preview.write_text(source.replace(marker, """captureSource: attempt > 1 ? card.modelData?.wayland ?? null : null
                                property int attempt: 0
                                Component.onCompleted: attempt = ++card.attempts"""))
        action=shell/'modules/bar/popouts/WindowActions.qml'
        action.write_text(action.read_text().replace('icon: "close"', 'objectName: "previewClose"; icon: "close"'))
    if os.environ.get('HICS_TEST_HISTORY_EDIT'):
        import hashlib
        payload=b'Pinned duplicate'
        duplicate=hashlib.sha256(b'text/plain;charset=utf-8\0'+payload).hexdigest()
        entries.append(dict(entries[2],id=duplicate,text=payload.decode(),mime='text/plain;charset=utf-8'))
        (history/duplicate).write_bytes(payload)
        (history/entries[0]['id']).write_bytes(b'x'*(1024*1024+1))
    (history/'index.json').write_text(json.dumps(dict(entries=entries)))
    if os.environ.get('HICS_TEST_INSPECTOR_SLOTS'):
        separate = os.environ['HICS_TEST_INSPECTOR_SLOTS'] != 'shared'
        (base/'config/hics/workspaces.json').write_text(json.dumps({'count':10,'per_monitor':separate,'monitor_bases':{'WAYLAND-1':0}}))
    (base/'config/hics/layouts.json').write_text('{"mode":"stacking"}')
    (base/'config/hics/dock.json').write_text('{"enabled":true,"position":"bottom","iconSize":44}')
    (base/'config/hics/shell.json').write_text('{"bar":{"statusIcons":[{"id":"audio","enabled":true}]}}')
    for name in ('hics-bars.so','hics-window-management.so','hics-motion.so','libhics-render-dispatch.so'):shutil.copy2(ROOT/'build'/name,base/'data/native'/name)
    shutil.copy2(ROOT/'build/third_party/phantomat/libspatialoverview.so',base/'data/native/libspatialoverview.so')
    (base/'user-data/applications/org.hics.Context.desktop').write_text('[Desktop Entry]\nType=Application\nName=Context fixture\nExec=kitty\nIcon=utilities-terminal\nStartupWMClass=org.hics.Context\n')
    config=ROOT/'shell/assets/hyprland/config';lua=base/'test.lua'
    lua.write_text('package.path='+json.dumps(str(config/'?.lua')+';')+'..package.path\npackage.preload["scheme.current"]=function()return require("scheme.default")end\nhl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\nhl.device({name="wl_pointer",enabled=false})\n'+''.join('dofile('+json.dumps(str(p))+')\n' for p in (config/'hyprland/animations.lua',config/'hyprland/gestures.lua',ROOT/'shell/assets/hyprland/layouts.lua')))
    busconf=base/'bus.conf';busconf.write_text('<busconfig><type>session</type><listen>unix:path='+str(base/'bus')+'</listen><auth>EXTERNAL</auth><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
    env=dict(os.environ,HOME=str(base/'home'),XDG_CONFIG_HOME=str(base/'config'),XDG_DATA_HOME=str(base/'user-data'),XDG_STATE_HOME=str(base/'state'),XDG_CACHE_HOME=str(base/'cache'),HYPRSTACK_DATA_DIR=str(base/'data'),AQ_BACKEND='wayland',DBUS_SYSTEM_BUS_ADDRESS='unix:path='+str(base/'absent-system'),PIPEWIRE_REMOTE='hics-interactions-absent',PULSE_SERVER='unix:'+str(base/'absent-pulse'),HICS_NO_ONBOARDING='1',GTK_A11Y='none')
    if os.environ.get('HICS_TEST_HISTORY_KEYS'):
        bindir=base/'bin';bindir.mkdir()
        copier=bindir/'wl-copy'
        copier.write_text('#!/bin/sh\ncat > "$HOME/received"\n[ -e "$HOME/allow-copy" ]\n')
        copier.chmod(0o755)
        env['PATH']=str(bindir)+os.pathsep+env['PATH']
    if os.environ.get('HICS_TEST_HIDE_RAISE_DEMANGLE'):
        # Keep line positions and the ELF export; hide only this display name.
        bindir=base/'bin';bindir.mkdir();wrapper=bindir/'nm'
        script = '#!/usr/bin/python3\nimport subprocess,sys\nr=subprocess.run('+repr([shutil.which('nm')])+'+sys.argv[1:],stdout=subprocess.PIPE)\ns=r.stdout\nif any("demangle" in a for a in sys.argv[1:]):s=s.replace(b"Desktop::CWindowState::raise(",b"Unavailable::raise(")\nsys.stdout.buffer.write(s)\nsys.exit(r.returncode)\n'
        wrapper.write_text(script);wrapper.chmod(0o755)
        env['PATH']=str(bindir)+os.pathsep+env['PATH']
    env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
    bus=subprocess.Popen(['dbus-daemon','--nofork','--print-address=1','--config-file='+str(busconf)],stdout=subprocess.PIPE,text=True);processes.append(bus);env['DBUS_SESSION_BUS_ADDRESS']=bus.stdout.readline().strip()
    with (base/'compositor.log').open('w') as log: compositor=subprocess.Popen(['Hyprland','--config',str(lua)],env=env,stdout=log,stderr=subprocess.STDOUT)
    processes.append(compositor)
    from diagnose_session_logout import MOCK
    mock_source=MOCK.replace('class Manager(dbus.service.Object):', "class Manager(dbus.service.Object):\n @dbus.service.method('org.freedesktop.login1.Manager',in_signature='b')\n def Suspend(self,interactive):\n  with open(os.environ['HICS_TEST_TRACE'],'a') as stream:stream.write('Suspend '+str(bool(interactive))+'\\n')")
    env.update(DBUS_SYSTEM_BUS_ADDRESS=env['DBUS_SESSION_BUS_ADDRESS'],HICS_TEST_TRACE=str(base/'logind.trace'))
    mock=subprocess.Popen(['python3','-c',mock_source],env=env,stdout=subprocess.PIPE,stderr=(base/'logind.log').open('w'),text=True);processes.append(mock)
    assert mock.stdout.readline().strip()=='ready'
    instance=wait(lambda:next((i for i in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if i['pid']==compositor.pid),None),'No compositor')
    resize_nested_compositor(compositor.pid)
    env.update(WAYLAND_DISPLAY=instance['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=instance['instance'])
    def ctl(*args):return subprocess.check_output(['hyprctl','-i',instance['instance'],*args],text=True,timeout=8).strip()
    assert ctl('plugin','load',str(base/'data/native/hics-motion.so'))=='ok'
    assert ctl('plugin','load',str(base/'data/native/libspatialoverview.so'))=='ok'
    def clients():return json.loads(ctl('-j','clients'))
    def window(process):return next((w for w in clients() if w['pid']==process.pid),None)
    def launch(command,extra=None):
        with (base/('app-'+str(len(processes))+'.log')).open('w') as log:p=subprocess.Popen(command,env=dict(env,**(extra or {})),stdout=log,stderr=subprocess.STDOUT)
        processes.append(p);wait(lambda:window(p),'Client did not map');return p
    # Real external windows, copied plugins and the production drawer root.
    if os.environ.get("HICS_TEST_SNAP_SPECIAL") or os.environ.get("HICS_TEST_PIP_SWITCH"):
        ctl("repl",'hl.dispatch(hl.dsp.focus({workspace="special:music"}))')
    a=launch(['kitty','--class','org.hics.Context','--title','Context A','-o','background=#b02020','-o','confirm_os_window_close=0','sleep','180'])
    b=launch(['kitty','--class','org.hics.ContextB','--title','Context B','-o','background=#2030b0','-o','confirm_os_window_close=0','sleep','180'])
    for p,x,y in ((a,120,180),(b,240,260)):
        ctl('repl','local w=hl.get_window('+json.dumps('address:'+window(p)['address'])+');hl.dispatch(hl.dsp.window.resize({window=w,x=500,y=340,relative=false}));hl.dispatch(hl.dsp.window.move({window=w,x='+str(x)+',y='+str(y)+',relative=false}))')
    sound=shell/'modules/InterfaceSounds.qml'
    sound.write_text(sound.read_text().replace('function play(event: string): void {', """property int keyTicks: 0
    property int buttonTicks: 0
    function play(event: string): void {
        if (event==="globalKey") ++keyTicks;
        if (event==="globalClick") ++buttonTicks;
        return;"""))
    (shell/'shell.qml').write_text('''//@ pragma AppId org.hics.Shell
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.Config
import Hyprstack.Services as Backend
import qs.components
import qs.components.controls as Controls
import qs.services
import qs.modules.drawers as Drawers
import qs.modules.session as Session
import "modules" as Sounds
import qs.modules.polkit as Auth
import qs.modules.switcher as Switcher
ShellRoot {
 id:root
 FloatingWindow {
  id:form
  visible:false
  implicitWidth:360
  implicitHeight:260
  contentItem.Tokens.screen:screen?.name??""
  contentItem.Config.screen:screen?.name??""
  property int selected:0
  Controls.SplitButton {
   id:split
   anchors.centerIn:parent
   menuItems:[
    Controls.MenuItem {text:"First"; onClicked:form.selected=1},
    Controls.MenuItem {text:"Second"; onClicked:form.selected=2},
    Controls.MenuItem {text:"Third"; onClicked:form.selected=3}
   ]
  }
 }
 NotifData {id:mailOne;appName:"Mail";summary:"Project";body:"<b>Re</b>view"}
 NotifData {id:mailTwo;appName:"Mail";summary:"Meeting";body:"<a href='https://example.org/review'>Tomorrow</a>"}
 NotifData {id:otherNotice;appName:"Calendar";summary:"Weekend";body:"Plans"}
 property bool checkAudio:false
 property bool showAuth:false
 QtObject {
  id:fixture
  property bool isResponseRequired:true
  property bool isCompleted:!root.showAuth
  property bool isCancelled:false
  property string inputPrompt:"Password"
  property bool responseVisible:false
  property bool failed:submissions>0
  property int submissions:0
  property string message:"Для изменения системного времени требуются права администратора."
  property string supplementaryMessage:""
  property bool supplementaryIsError:false
  property var identities:[{displayName:"Paper",string:"paperos"}]
  property var selectedIdentity:identities[0]
  signal authenticationFailed()
  function cancelAuthenticationRequest(){root.showAuth=false}
  function submit(value){submissions++;authenticationFailed()}
 }
 Auth.AuthDialog {id:auth;flow:fixture;screen:win.screen}
 QtObject {
  id:changes
  property bool pending:false
  property bool reverted:false
  property bool busy:false
  property string error:""
  property int secondsLeft:12
  function confirm(){pending=false}
  function revert(){reverted=true;pending=false}
 }
 TimedConfirmation {
  id:activeTrial
  modelData:win.screen
  name:"test-confirmation"
  controller:changes
  heading:"Keep display settings?"
  symbol:"desktop_windows"
  duration:15
  detail:"Verify all displays."
  countdown:"12 seconds remaining"
 }

 property bool feedback:false
 Sounds.InterfaceSounds {id:sounds;options:({globalKey:root.feedback,globalClick:root.feedback})}
 FrameAnimation {running:root.checkAudio;onTriggered:{const p=ShellState.componentsFor(win.screen).panels;const a=root.box(p.osdWrapper),b=root.box(p.popoutsWrapper);if(a.w>2&&b.h>2&&a.x<b.x+b.w&&b.x<a.x+a.w&&a.y<b.y+b.h&&b.y<a.y+a.h){console.error("AUDIO_OVERLAP",JSON.stringify(a),JSON.stringify(b));Qt.exit(9);}}}
 Item { id: fixtureGroup; property var windows: [] }
 function captureCount(item,ready=false) {
   if(!item) return 0;
   if(item.objectName==="panelTaskCapture") return item.active && (!ready || item.item?.hasContent) ? 1 : 0;
   let n=0;for(const child of item.children??[])n+=captureCount(child,ready);return n;
 }
 Switcher.WindowSwitcher {id: switchPicker}
 Switcher.SnapAssist { id: snapPicker; blocked: false }
 Drawers.ContentWindow {id:win;targetScreen:Quickshell.screens[0]}
 Drawers.Exclusions {screen:Quickshell.screens[0];bar:win.bar}
 Session.LogoutBlockersWindow {id:logout;visible:false;blockers:[{name:"Private editor",reason:"Unsaved data"}];onCancelRequested:visible=false}
 Component.onCompleted:{ShellState.shellRoot=root;GlobalConfig.utilities.enabled=false;}
 function find(item,name){if(item.objectName===name)return item;for(const child of item.children??[]){const found=find(child,name);if(found)return found;}return null;}
 function powerIcon(item){if(item.text==="power_settings_new"&&item.visible)return item;for(const child of item.children??[]){const found=powerIcon(child);if(found)return found;}return null;}
 function audioIcon(item){if(item.name==="audio"&&item.visible)return item;for(const child of item.children??[]){const found=audioIcon(child);if(found)return found;}return null;}
 function actions(item,result){if(item.objectName?.startsWith("windowAction_"))result.push({name:item.objectName,icon:item.icon,box:box(item),focused:item.menuFocused});for(const child of item.children??[])actions(child,result);}
 function calendarAligned(panel) {
    const row=find(panel,"calendarWeekdays"), grid=find(panel,"calendarDates");
    if (!row || !grid || !grid.visible) return false;
    const headers=row.contentItem.children, dates=grid.contentItem.children;
    for (let i=0;i<42;i++) {
        const date=dates[i], header=headers[i%7];
        // Async loaders can display implicit sizes before Qt lays out the row.
        if (date && header && Math.abs(date.implicitWidth-header.implicitWidth)>1) return false;
        if (!date || !header || date.width<=0 || header.width<=0) return false;
        const center=date.mapToItem(header,date.width/2,0).x;
        if (Math.abs(center-header.width/2)>1) return false;
    }
    return true;
 }
 function box(item){if(!item)return null;const p=item.mapToItem(win.contentItem,0,0);return {x:p.x,y:p.y,w:item.width,h:item.height,visible:item.visible};}
 property var previousGroups
 IpcHandler {
  target:"interactions"
  function wake():string {
   Brightness.monitors[0].brightness=0.25;
   const requests=Weather.locationGeneration;
   Comfort.clock=1;
   ControlLayout.reports={old:{until:1},live:{until:Date.now()+60000}};
   Notifs.list=[mailOne,mailTwo];
   mailOne.popup=true; mailOne.popupDeadline=1;
   mailTwo.popup=true; mailTwo.popupDeadline=Date.now()+60000;
   Time.date=new Date(2026,11,21);
   Backend.SessionManager.resumed();
   return JSON.stringify([Comfort.clock>1,Object.keys(ControlLayout.reports),
      mailOne.popupDeadline,mailTwo.popupDeadline>Date.now(),requests]);
  }
  function checkDimmer():bool {
   const monitor=Brightness.monitors[0];
   if (monitor.brightness!==0.72) return false;
   monitor.software=true;
   monitor.brightness=0.4;
   GlobalConfig.services.weatherEnabled=false;
   Backend.SessionManager.resumed();
   return !monitor.refresh.running && monitor.brightness===0.4;
  }
  function widget(name:string):string {
   const panels=ShellState.componentsFor(win.screen).panels;
   const node=find(name==="controlWidgetReveal"?panels.session:name.startsWith("forecast")?find(panels.dashboard,"dashboardWidgetReveal"):panels.dashboard,name);
   if (!node) return "null";
   const result=Object.assign(box(node),{progress:node.progress,offset:node.contentX});
   if (name.endsWith("WidgetReveal")) {
    const stage=node.stageItem;
    result.fits=stage.opacity===0 || (stage.width*stage.scale<=node.width+0.5 && stage.height*stage.scale<=node.height+0.5);
    result.sampling=node.preview.active || stage.layer.enabled;
   }
   return JSON.stringify(result);
  }
  function weatherState():string {
   return JSON.stringify([Weather.provider, Weather.backup, Weather.activeProvider, Weather.loading,
     Weather.forecast.length, Weather.error, Weather.loc]);
  }
  function weatherGeneration():int { return Weather.locationGeneration; }
  function weatherRequests():int { return Weather.requests; }
  function configProbe():string {
   const client=Hypr.toplevels.values.find(w=>w.lastIpcObject?.stableId);
   if(!client)return "null";
   const key=client.lastIpcObject.address, original=Hypr.windowStates;
   const fixture={};fixture[key]={id:"stale",minimized:{workspace:1}};
   Hypr.windowStates=fixture;
   const wrong=Hypr.isMinimized(client);
   Hypr.windowStates=original;
   return JSON.stringify([wrong,Hypr.layoutMode,Hypr.workspaceCount,DockConf.iconSize,DockConf.lift,
       Hypr.stableHex("0x00AB"),Hypr.stableHex(171)]);
  }
  function calendar():string {
   const panel=ShellState.componentsFor(win.screen).panels.dashboard;
   const grid=find(panel,"calendarDates"), marker=find(panel,"calendarToday");
   return JSON.stringify([grid?.year,grid?.month,marker?.todayItem?.model?.day??0]);
  }
  function command(value:string):void {
   if(value==="weatherMoscow") {
    Weather.selectCity({name:"Москва",latitude:55.7558,longitude:37.6173});
    GlobalConfig.services.weatherEnabled=true;
   }
   if(value==="weatherMet") Weather.chooseProvider("met.no");
   if(value==="weatherSwap") Weather.chooseProvider("wttr.in");
   if(value==="enableWeather") GlobalConfig.services.weatherEnabled=true;
   if(value.startsWith("date:")) Time.date=new Date(...JSON.parse(value.slice(5)));
   if(value==="browse") win.screenState.dashboardMonth=2027*12+4;
   if(value==="today") win.screenState.dashboardMonth=-1;
   const panels=ShellState.componentsFor(win.screen).panels;
   if(value.startsWith("editHistory:"))find(panels.clipboard,"historyContent").startEditing(Clipboard.entries.find(e=>e.id===value.slice(12)));
   if(value==="duplicateText")find(panels.clipboard,"historyEditor").text="Pinned duplicate";
   if(value==="searchHistory")Clipboard.query="Example";
   if(value==="clipboard")win.screenState.clipboard=true;
   if(value==="switch")WindowSwitcher.step(1);
   if(value==="acceptSwitch")WindowSwitcher.accept();
   if(value==="cancelSwitch")WindowSwitcher.close(false);
   if(value==="sidebar"){Notifs.list=[mailOne,mailTwo,otherNotice];win.screenState.sidebar=true;}
   if(value==="filter"){const field=find(panels.sidebar,"notificationSearch");field.forceActiveFocus();field.text="review";}
   if(value==="tileLayout")LauncherPrefs.set("layout","tiles");
   if(value==="minimalLayout")LauncherPrefs.set("layout","minimal");
   if(value==="authFixture")root.showAuth=true;
   if(value==="trialFixture")changes.pending=true;
   if(value==="enableCorner")GlobalConfig.utilities.enabled=true;
   if(value==="utilities"){GlobalConfig.session.enabled=false;GlobalConfig.utilities.enabled=true;win.screenState.utilities=true;}
   if(value==="recordMenu")find(panels.utilities,"recordingModePicker").expanded=true;
   if(value==="confirmFixture")panels.utilities.pendingDeletion="fixture.mp4";
   if(value==="hideUtilities"){win.screenState.utilities=false;GlobalConfig.utilities.enabled=false;GlobalConfig.session.enabled=true;}
   if(value==="openForm")form.visible=true;
   if(value==="openMenu"){split.stateLayer.forceActiveFocus(Qt.TabFocusReason);split.expanded=true;}
   if(value==="hideForm")form.visible=false;
   if(value==="feedback")root.feedback=!root.feedback;
   if(value==="private")ShellState.privateInput=!ShellState.privateInput;
   if(value==="launcher")ShellState.setLauncher(win.screenState,true);
   if(value==="grid")find(panels.dock,"dockAppsButton").activate(Qt.LeftButton);
   if(value==="close"){root.checkAudio=false;ShellState.closeDrawers();}
   if(value==="staleTitle")Hypr.titlebarMenuRequested({address:"0x0",stableId:"dead",monitor:Hypr.focusedMonitor.name});
   if(value==="openOverview")Overview.toggle();
   if(value==="refreshOverview")Overview.refresh();
   if(value==="dashboard")win.screenState.dashboard=true;
   if(value==="logout")logout.visible=true;
   if(value==="session")win.screenState.session=true;
   if(value==="lastTask"||value==="firstTask"){
    const buttons=find(win.bar,"taskbarTasks").buttons;
    Hypr.windowAction("activate",buttons.itemAt(value==="lastTask"?buttons.count-1:0).windows[0]);
   }
   if(value==="panelTitle" || value==="hideTitle"){
    const list=GlobalConfig.bar.entries;
    list.clear();
    for(const id of ["logo","spacer","activeWindow","tasks","spacer","clock"]) list.insert({id,enabled:id!=="activeWindow"||value==="panelTitle"});
   }
   if(value==="compactTasks")GlobalConfig.bar.height=32;
   if(value==="largeTasks")GlobalConfig.bar.height=96;
   if(value==="testTerminal")GlobalConfig.general.apps.terminal=["hics-test-terminal","--fixture"];
   if(value==="middleLaunch")DockConf.setMiddleClick("launch");
   if(value==="middleOff")DockConf.setMiddleClick("none");
   if(value==="panelTasks"){
    const list=GlobalConfig.bar.entries;
    list.clear();
    for(const id of ["logo","spacer","tasks","spacer","clock"]) list.insert({id,enabled:true});
   }
   if(value==="showGroup"){
    fixtureGroup.windows=Hypr.toplevels.values.slice();
    panels.popouts.taskButton=fixtureGroup;
    panels.popouts.currentCenter=win.width/2;
    panels.popouts.currentName="tasks";
    panels.popouts.hasCurrent=true;
   }
   if(value==="inspectWindow")panels.popouts.detach("winfo");
   if(value==="privateScreen"){Presentation.hidePrivateContent=true;Presentation.begin(win.screen.name);}
   if(value==="privateOther"){Presentation.hidePrivateContent=true;Presentation.begin("HICS-SNAP");}
   if(value==="publicScreen")Presentation.end();
   if(value==="emptyGroup")fixtureGroup.windows=[];
   if(value.startsWith("popout/")){
    panels.popouts.currentCenter=win.width-180;
    panels.popouts.currentName=value.slice(7);
    panels.popouts.hasCurrent=true;
   }
   if(value==="testNetwork"){
    const state=panels.popouts.current.popouts;
    state.pendingNetwork={ssid:"<Test network>"};
    state.currentName="wirelesspassword";
   }
   if(value==="osdOff")GlobalConfig.osd.enabled=false;
   if(value==="osdTest"){GlobalConfig.osd.enabled=true;GlobalConfig.osd.enableBrightness=false;GlobalConfig.osd.enableMicrophone=false;GlobalConfig.osd.hideDelay=500;}
   if(value==="osdMic")GlobalConfig.osd.enableMicrophone=true;
   if(value==="micVolume")panels.osd.show("sourceVolume");
   if(value==="micMute")panels.osd.show("sourceMuted");
   if(value==="brightness")panels.osd.show("brightness");
   if(value==="audio"){root.checkAudio=true;panels.popouts.currentName="audio";panels.popouts.currentCenter=win.width-100;panels.popouts.hasCurrent=true;panels.osd.show();}
  }
  function groupState():string {
   const bar=find(win.bar,"taskbarTasks"),dock=ShellState.componentsFor(win.screen).panels.dock;
   const groups=bar?.groups ?? [];
   const summarize=list=>list.map(g=>[g.key,g.windows.map(w=>w.lastIpcObject.pid)]);
   const same=root.previousGroups===groups;
   root.previousGroups=groups;
   return JSON.stringify({bar:summarize(groups),dock:summarize(dock.groups),same,
       shared:groups===dock.groups,active:Hypr.activeToplevel?.lastIpcObject.pid});
  }
  function inspectorAction(name:string):bool {
    const panel=ShellState.componentsFor(win.screen).panels.popouts.winfo;
    const button=find(panel,"inspector"+name);
    if(!button?.visible || !button.enabled)return false;
    if(name==="Workspaces")button.activateButton();
    else button.clicked();
    return true;
  }
  function snapSerial():int {return snapPicker.offer?.serial ?? 0;}
  function switchScope():string {return JSON.stringify({
    current:Hypr.switcherCurrentWorkspace,
    pids:WindowSwitcher.windows.map(w=>w.lastIpcObject.pid),
    ready:WindowSwitcher.taskList().map(w=>w.lastIpcObject.pid)
  });}
  function desktopIds():string {
   const strip=find(win.bar,"taskbarWorkspaces");
   const homes={};
   for(const t of Hypr.toplevels.values){
    const id=Hypr.homeId(t);
    homes[t.lastIpcObject?.pid]=[id,Hypr.isMinimized(t),Hypr.toplevelsForWs(id).length,t.workspace?.name];
   }
   return JSON.stringify({ordinary:strip?.wsIds,homes,rects:Hypr.captureRects(win.screen)});
  }
  function state():string {
   const p=ShellState.componentsFor(win.screen).panels,m=find(win.contentItem,"windowMenu");let menuActions=[];root.actions(m,menuActions);
   const picker=find(p.utilities,"recordingModePicker");
   const inbox=find(p.sidebar,"sidebarNotifications"),search=find(p.dock,"dockLauncherSearch");
   const strip=p.popouts.currentName==="tasks" ? find(p.popouts.current??p.popouts,"panelTaskStrip") : null;
   const title=find(win.bar,"taskbarActiveWindow");
   const tasks=find(win.bar,"taskbarTasks");
   const group=tasks?.buttons?.itemAt(0);
   const viewport=group?.parent?.parent?.parent;
   const taskScroll=group?.menuViewport;
   const historyList=find(p.clipboard,"historyEntries");
   let genericIcons=0;
   const snapGrid=find(snapPicker.contentItem,"snapCandidates");
   const snapPanel=snapGrid?.parent?.parent;
   const grid=("testCards" in switchPicker) ? (WindowSwitcher.opened ? switchPicker.testCards : snapGrid) : null;
   const cards=[];
   for(let i=0;i<(grid?.count??0);i++){
    const c=WindowSwitcher.opened ? grid.itemAt(i) : grid.itemAtIndex(i);
    if(c){
      cards.push([c.caption,c.capturing]);
      if(c.appIcon===Quickshell.iconPath("application-x-executable"))genericIcons++;
    }
   }
   return JSON.stringify({cards,genericIcons,privateOther:Presentation.active && Presentation.screenName==="HICS-SNAP",snapPanel:snapPanel ? [snapPanel.x,snapPanel.y,snapPanel.width,snapPanel.height] : [],snapIndex:snapGrid?.currentIndex,snapPid:snapGrid?.currentItem?.modelData?.lastIpcObject?.pid,snapGrid:snapGrid?[snapGrid.count,snapGrid.columns,snapGrid.height,snapGrid.cellHeight]:[],indicator:[win.screenState.osd,p.osd.adjustedControl],snapReady:Hypr.toplevels.values.filter(w=>w.lastIpcObject?.stableId).length,clipboard:win.screenState.clipboard,historyCount:Clipboard.entries.length,
    draftLength:find(p.clipboard,"historyEditor")?.text.length,historyBusy:Clipboard.busy,historyError:Clipboard.lastError,historyIndex:historyList?.currentIndex,historyId:historyList?.currentItem?.modelData?.id,confirmClear:box(find(p.clipboard,"confirmHistoryClear")),filteredCount:Clipboard.filteredEntries.length,clearHistory:box(find(p.clipboard,"clearHistory")),switching:WindowSwitcher.opened,switchIndex:WindowSwitcher.index,switchCount:WindowSwitcher.windows.length,switchPid:WindowSwitcher.selected?.lastIpcObject?.pid,
    focusedAction:menuActions.find(row=>row.focused)?.name??"",authFocused:auth.inputFocused,showAuth:root.showAuth,authCount:fixture.submissions,
    canSubmit:auth.canSubmit,trialFocused:changes.pending && activeTrial.activeFocusItem!==null,reverted:changes.reverted,
    aligned:win.screenState.dashboard && calendarAligned(p.dashboard),
    resourcesTab:box(find(p.dashboard,"dashboardTab_2")),tab:win.screenState.dashboardTab,sidebar:win.screenState.sidebar,notices:inbox?.matches.length,clear:find(p.sidebar,"clearAllNotifications")?.visible,
    columns:search?.browser?.columns,appIndex:search?.browser?.view?.currentIndex,
    resultActions:box(find(p.dock,"launcherResultActions")),choosing:search?.browser?.choosing,
    bottomBar:win.bar.atBottom,powerIcon:box(powerIcon(win.bar)),withVitals:win.screenState.withVitals,centerBox:box(p.session),dockBox:box(p.dock),quick:box(find(p.session,"quick-keepAwake")),centerPower:box(find(p.session,"centerPower")),powerAction:box(find(p.session,"hold-shutdown")),detail:find(p.session,"unifiedCenter")?.expandedTile,recordPicker:box(picker),recordOpen:!!picker?.expanded,confirmingDelete:!!p.utilities.pendingDeletion,popupFocus:win.popupFocus,form:form.visible,expanded:split.expanded,cursor:split.menu.cursorIndex,selected:form.selected,menuFocus:split.menu.activeFocus,connected:sounds.feedbackConnected,keys:sounds.keyTicks,buttonsReceived:sounds.buttonTicks,overview:Overview.active,overviewAddress:Overview.selectedAddress,overviewSize:[Overview.snapshot.width,Overview.snapshot.height],overviewWorkspace:Overview.selectedWorkspace,overviewCached:!!Overview.windowCache,overviewWindows:Overview.snapshot.windows,overviewFrames:Overview.frames,nativeOverview:Overview.nativeStarted,dashboard:win.screenState.dashboard,session:win.screenState.session,suspend:box(find(p.session,"sessionSuspendButton")),logout:logout.visible,
    launcher:win.screenState.launcher,listOpen:p.dock.listOpen,list:box(p.dock.listSurface),normalLauncher:p.launcher.visible,draggingFiles:p.dock.draggingFiles,fileDragTarget:p.dock.fileDragTarget,
    taskTargets:tasks?.lastTargets ? JSON.parse(tasks.lastTargets) : [],
    panelScale:win.bar.panelScale,taskHeight:tasks?.buttonHeight,
    taskFocus:group?.focusedIndex ? group.focusedIndex() : -1, middleClick:DockConf.middleClick,
    taskPids:group?.windows.map(w=>w.lastIpcObject.pid),
    taskBounds:viewport?[viewport.mapToItem(win.contentItem,0,0).x,viewport.mapToItem(win.contentItem,viewport.width,0).x]:[],
    titleBox:box(title),titleText:title?.windowTitle,titleElided:title?.current?.truncated,dockEnabled:DockConf.enabled,offset:viewport?.contentX,viewportWidth:viewport?.width,taskLeft:tasks?.selectionButton?.x,taskWidth:tasks?.selectionButton?.width,menuRows:group?.menuRows,menuLabel:group?.firstLabel ? group.firstLabel() : "",taskBox:box(group),groupActive:group?.windows.indexOf(Hypr.activeToplevel),groupSize:group?.windows.length,taskOpen:group?.popupOpen,taskScroll:taskScroll?[taskScroll.height,taskScroll.contentHeight,taskScroll.contentY]:[],
    inspectorFrame:!!find(p.popouts.winfo,"inspectorCapture")?.readyFrame,
    activeFrame:!!find(p.popoutsWrapper,"panelActiveCapture")?.readyFrame,
    inspecting:p.popouts.isDetached,infoLoaded:p.popouts.winfo.active,privateScreen:Presentation.privateOn(win.screen),firstPreview:fixtureGroup.windows[0]?.lastIpcObject?.address,previewClose:strip?box(find(strip,"previewClose")):null,strip:box(strip),stripX:strip?.contentX,captures:root.captureCount(strip),framesReady:root.captureCount(strip,true),panelOpen:p.popouts.hasCurrent,
    audioIcon:box(root.audioIcon(win.bar)),osd:box(p.osdWrapper),currentPanel:p.popouts.currentName,selectedNetwork:p.popouts.current?.network?.ssid??"",
    popout:box(p.popoutsWrapper),menu:m.visible,menuBox:box(find(m,"titlebarContextMenu")),
    menuTitle:find(m,"windowAction_keep-above")?.parent.children[0]?.text,
    actions:menuActions,buttons:p.dock.motionButtons.filter(b=>b.objectName==="dockTaskButton").map(b=>({key:b.group.key,box:box(b),pulse:b.highlightPulse}))});
  }
 }
}''')
    qsenv=dict(env,QT_QPA_PLATFORM='wayland',**snapshot_qml_runtime(ROOT,base))
    if os.environ.get('HICS_TEST_PANEL_LAUNCH'):
        # Don't involve the host's systemd manager or a real terminal.
        runtime=base/'run';runtime.mkdir(mode=0o700)
        (runtime/'hypr').mkdir()
        (runtime/'hypr'/instance['instance']).symlink_to(Path(env['XDG_RUNTIME_DIR'])/'hypr'/instance['instance'])
        qsenv.update(XDG_RUNTIME_DIR=str(runtime),WAYLAND_DISPLAY=str(Path(env['XDG_RUNTIME_DIR'])/env['WAYLAND_DISPLAY']))
        bindir=base/'bin';bindir.mkdir()
        qsenv['PATH']=str(bindir)+os.pathsep+env['PATH']
        work=base/'working directory';work.mkdir()
        shortcut=base/'user-data/applications/org.hics.Context.desktop'
        shortcut.write_text('[Desktop Entry]\nType=Application\nName=Context fixture\nTerminal=true\nPath='+str(work)+'\nExec=/bin/true "two words" %c %U\n')
        marker=base/'home'/'launched'
        for launcher in ('hics-test-terminal','gio'):
            probe=bindir/launcher
            probe.write_text('#!/usr/bin/python3\nimport sys,os,json,pathlib\n'
                             'pathlib.Path.home().joinpath("launched").write_text(json.dumps([os.getcwd(),*sys.argv]))\n')
            probe.chmod(0o700)
    qsenv.setdefault("QS_DISABLE_DMABUF", "1")  # nested hics-shell launcher policy
    with (base/'shell.log').open('w') as log:qs=subprocess.Popen([QS,'-p',str(shell)],env=qsenv,stdout=log,stderr=subprocess.STDOUT)
    processes.append(qs)
    def ipc(method,*args):
        r=subprocess.run([QS,'ipc','--pid',str(qs.pid),'call','interactions',method,*args],env=qsenv,capture_output=True,text=True,timeout=8)
        assert r.returncode==0,r.stderr+(base/'shell.log').read_text()[-2500:]
        return r.stdout.strip()
    wait(lambda:qs.poll() is not None or 'shell.qml' in (base/'shell.log').read_text(),'No shell startup')
    time.sleep(.8)
    assert qs.poll() is None,(base/'shell.log').read_text()
    def state():return json.loads(ipc('state'))
    def command(value):ipc('command',value)
    for protocol,source,name,packages in [('wlr-virtual-pointer-unstable-v1.xml','virtual-pointer.c','pointer',['wayland-client']),('virtual-keyboard.xml','virtual-keyboard-stream.c','keyboard',['wayland-client','xkbcommon'])]:
        stem='virtual-pointer' if name=='pointer' else 'virtual-keyboard'
        for flag,suffix in [('client-header','.h'),('private-code','.c')]:subprocess.run(['wayland-scanner',flag,str(ROOT/'tests/fixtures'/protocol),str(base/(stem+suffix))],check=True)
        flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs',*packages],text=True))
        subprocess.run(['cc',str(ROOT/'tests/fixtures'/source),str(base/(stem+'.c')),'-I',str(base),*flags,'-o',str(base/name)],check=True)
    def input_process(name):
        p=subprocess.Popen([str(base/name)],env=dict(env,HYPRSTACK_POINTER_WIDTH='1280',HYPRSTACK_POINTER_HEIGHT='900'),stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,bufsize=1);processes.append(p);assert p.stdout.readline().strip()=='ready';return p
    pointer=input_process('pointer');keyboard=input_process('keyboard')
    def send(p,line):p.stdin.write(line+'\n');p.stdin.flush();assert p.stdout.readline().strip()=='ok'
    def move(x,y):send(pointer,f'move {int(x)} {int(y)}')
    def click(x,y,button=272):move(x,y);send(pointer,f'button {button} 1');send(pointer,f'button {button} 0')
    def escape():send(keyboard,'key 1 1');send(keyboard,'key 1 0')
    if os.environ.get("HICS_TEST_SWITCH_SCOPE"):
        wait(lambda:state()["snapReady"]==2,"Missing initial switcher clients")
        def scope():return json.loads(ipc('switchScope'))
        def configure(enabled):
            settings=subprocess.run(['python3',str(shell/'assets/layout_controls.py'),'save'],
                input=json.dumps({'switcherCurrentWorkspace':enabled}),env=env,capture_output=True,text=True,timeout=10)
            assert settings.returncode==0 and json.loads(settings.stdout)['switcherCurrentWorkspace']==enabled,settings.stdout
            wait(lambda:scope()['current']==enabled,'Live Alt+Tab filter setting not applied',4)
        def expect(*items):
            expected=sorted(p.pid for p in items)
            wait(lambda:sorted(scope()['ready'])==expected,lambda:('Candidates',expected,scope()),4)
            command('switch')
            wait(lambda:sorted(scope()['pids'])==expected,lambda:('Switch grid',expected,scope()),3)
            command('cancelSwitch')
            wait(lambda:not scope()['pids'],'Switcher stayed open')
        def act(client,op):
            w=window(client)
            ctl('repl','hyprstack_layouts.action('+','.join(json.dumps(v) for v in (op,w['address'],w['stableId']))+')')
        def minimize(client):
            act(client,'minimize')
            wait(lambda:window(client)['workspace']['name'].startswith('special:hyprstack-minimized-'),'Minimization failed')
        expect(a,b)
        assert not scope()['current']
        ctl('repl','hl.dispatch(hl.dsp.focus({workspace="2"}))')
        c=launch(['kitty','--class','org.hics.OtherDesktop','sleep','90'])
        expect(a,b,c)
        configure(True)
        expect(c)
        minimize(c)
        ctl('repl','hl.dispatch(hl.dsp.focus({workspace="1"}))')
        minimize(b)
        act(a,'activate')
        expect(a,b)
        command('switch')
        wait(lambda:state().get('switchPid')==b.pid,'Missing local minimized client')
        command('acceptSwitch')
        wait(lambda:json.loads(ctl('-j','activewindow')).get('pid')==b.pid,'Minimized window did not restore')
        print('PASS: Alt+Tab filters by home workspace and restores minimized clients',flush=True)
        ctl('repl','hl.dispatch(hl.dsp.window.pin({action="enable"}))')
        wait(lambda:window(b)['pinned'],'Could not pin fixture window')
        ctl('repl','hl.dispatch(hl.dsp.focus({workspace="3"}))')
        wait(lambda:window(b)['workspace']['id']==3,'Pin did not follow desktop')
        minimize(b)
        ctl('repl','hl.dispatch(hl.dsp.focus({workspace="1"}))')
        expect(a,b)
        def panel():return json.loads(ipc('desktopIds'))
        def pinned_home():
            snap=json.loads(ctl('repl','return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))
            return next((w['workspace'] for w in snap['windows'] if w['address']==window(b)['address']),None)
        wait(lambda:3 not in panel()['ordinary'] and pinned_home()==1,
             lambda:('Minimized pin retained a phantom desktop',panel(),pinned_home()),4)
        act(b,'activate')
        wait(lambda:window(b)['pinned'] and window(b)['workspace']['id']==1,'Pin restored on wrong desktop')
        print('PASS: minimized pin follows active desktop without occupying the previous one',flush=True)
        ctl('repl','hl.dispatch(hl.dsp.focus({workspace="special:music"}))')
        d=launch(['kitty','--class','org.hics.SpecialDesktop','sleep','90'])
        expect(b,d)
        configure(False)
        expect(a,b,c,d)
        print('PASS: pinned and special windows, global Alt+Tab restored without shell restart')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_MOVE_KEYS"):
        wait(lambda:state()["snapReady"]==2,"Missing test windows")
        def shifted(code):
            send(keyboard,'modifiers 65')
            send(keyboard,f'key {code} 1')
            send(keyboard,f'key {code} 0')
            send(keyboard,'modifiers 0')
        def focus_process(client):
            ctl('repl','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+window(client)['address'])+')}))')
            wait(lambda:json.loads(ctl('-j','activewindow')).get('pid')==client.pid,'Cannot focus test window')
        focus_process(b)
        ctl('repl','hyprstack_layouts.configure({stackSnapAssist=false})')
        args=','.join(json.dumps(arg) for arg in (window(b)['address'],window(b)['stableId'],'bottom-right','WAYLAND-1'))
        assert ctl('repl','return hyprstack_layouts.snap('+args+')')=='true'
        wait(lambda:window(b)['at'][0]>=630 and window(b)['at'][1]>400,'No initial corner')
        shifted(103)  # Up
        wait(lambda:window(b)['at'][0]>=630 and window(b)['at'][1]<180,
             lambda:('Super+Shift+Up did not move corner',window(b)['at']),3)
        shifted(105)  # Left
        wait(lambda:max(window(b)['at'])<180,'Super+Shift+Left did not move corner',3)
        print('PASS: real stacking shortcuts move the snapped corner')
        assert ctl('repl','return hyprstack_layouts.set_mode("scrolling")')=='true'
        wait(lambda:not window(b)['floating'],'No scrolling column')
        focus_process(b)
        def column(client):
            return int(ctl('repl','return hl.get_window('+json.dumps('address:'+window(client)['address'])+').layout.column.index'))
        original,neighbour=column(b),column(a)
        assert original!=neighbour
        shifted(35 if original>neighbour else 38)  # H or L
        wait(lambda:column(b)==neighbour and column(a)==original,'Failed to swap scrolling columns',3)
        shifted(36)  # J
        wait(lambda:window(b)['workspace']['id']==2 and json.loads(ctl('-j','activeworkspace'))['id']==2,
             'Super+Shift+J did not move to next desktop',3)
        shifted(37)  # K
        wait(lambda:window(b)['workspace']['id']==1 and json.loads(ctl('-j','activeworkspace'))['id']==1,
             'Super+Shift+K did not return to first desktop',3)
        print('PASS: scrolling shortcuts transfer the active window and follow it')
        def follow_moves(enabled):
            settings=subprocess.run(['python3',str(shell/'assets/layout_controls.py'),'save'],
                input=json.dumps({'followWorkspaceMove':enabled}),env=env,capture_output=True,text=True,timeout=10)
            assert settings.returncode==0 and json.loads(settings.stdout)['followWorkspaceMove']==enabled,settings.stdout
        follow_moves(False)
        shifted(36)
        wait(lambda:window(b)['workspace']['id']==2 and json.loads(ctl('-j','activeworkspace'))['id']==1,
             'The stay option switched workspace',3)
        wait(lambda:json.loads(ctl('-j','activewindow')).get('pid')==a.pid,'Remaining window did not get focus',3)
        follow_moves(True)
        shifted(36)
        wait(lambda:window(a)['workspace']['id']==2 and json.loads(ctl('-j','activeworkspace'))['id']==2,
             'Re-enabling follow had no effect',3)
        print('PASS: live workspace follow option keeps focus with the remaining client or follows the transferred one')
        follow_moves(False)
        def move_inspected(identity):
            args=','.join(json.dumps(arg) for arg in ('move-desktop:1',window(b)['address'],identity))
            ctl('repl','hyprstack_layouts.action('+args+')')
        move_inspected(window(a)['stableId'])
        assert window(b)['workspace']['id']==2,'Stale inspector moved another window'
        move_inspected(window(b)['stableId'])
        wait(lambda:window(b)['workspace']['id']==1 and window(a)['workspace']['id']==2
             and json.loads(ctl('-j','activeworkspace'))['id']==2,'Inspector ignored target or follow preference',3)
        print('PASS: inspector move validates identity and respects stay-on-desktop')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_WINDOW_PRIVACY"):
        wait(lambda:state()["snapReady"]==2,"Missing clients")
        def inspect(proc):
            ctl('repl','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+window(proc)['address'])+')}))')
            command('popout/activewindow')
            wait(lambda:state()['panelOpen'],'Missing title preview')
            wait(lambda:state()['activeFrame'],'Missing active window capture',4)
            command('inspectWindow')
            wait(lambda:state()['infoLoaded'] and state()['inspectorFrame'],'Missing window information or frame',4)
        if os.environ.get('HICS_TEST_INSPECTOR_SLOTS'):
            last = 1000001 if separate else 12
            ctl('repl','for i=1,11 do hyprstack_layouts.desktop_state(hl.get_active_monitor(),{action="add"}) end')
            ctl('repl',f'hyprstack_layouts.desktop_state(hl.get_active_monitor(),{{action="reorder",source={last},target={last-1}}})')
            ctl('repl','hyprstack_layouts.configure({followWorkspaceMove=false})')
            inspect(a)
            def press(name):
                return ipc('inspectorAction',name)=='true'
            assert press('Workspaces')
            wait(lambda:press('Next'),'Overflow slots not reachable',4)
            assert press('Previous')
            assert press('Next')
            assert not press('Slot13')
            assert press('Slot11')
            wait(lambda:window(a)['workspace']['id']==last,'Wrong physical desktop after reorder',4)
            assert json.loads(ctl('-j','activeworkspace'))['id']==1
            def panel_ids():
                return json.loads(ipc('desktopIds')).get('ordinary')
            wait(lambda:panel_ids()==[1,last],lambda:('Wrong occupied slots',panel_ids()),4)
            ctl('repl',f'hyprstack_layouts.desktop_state(hl.get_active_monitor(),{{action="reorder",source={last},target=1}})')
            wait(lambda:panel_ids()==[last,1],lambda:('Panel ignored reorder',panel_ids()),4)
            print('PASS: inspector reaches reordered overflow slot without following the window')
            print('PASS: panel tracks occupied desktops across overflow reorder')
            raise SystemExit(0)
        inspect(a)
        assert ipc('inspectorAction','Confirm')=='false'
        assert ipc('inspectorAction','Force')=='true'
        assert a.poll() is None
        assert ipc('inspectorAction','Force')=='true'
        assert ipc('inspectorAction','Confirm')=='false'
        command('privateScreen')
        wait(lambda:state()['privateScreen'],'Missing presentation mode')
        wait(lambda:not state()['inspecting'] and not state()['infoLoaded'] and not state()['activeFrame'] and not state()['panelOpen'],'Private screen retained window inspector',3)
        command('inspectWindow')
        assert not state()['inspecting']
        for request in ('showGroup','popout/activewindow'):
            command(request)
            wait(lambda:not state()['panelOpen'] and not state()['captures'],
                 'Private screen allowed a window preview via '+request,2)
        command('publicScreen')
        inspect(b)
        assert ipc('inspectorAction','Close')=='true'
        wait(lambda:b.poll() is not None and a.poll() is None,'Close missed the inspected client')
        wait(lambda:not state()['inspecting'] and not state()['infoLoaded'],'Closed window retained focus grab',4)
        inspect(a)
        assert ipc('inspectorAction','Force')=='true'
        assert a.poll() is None
        assert ipc('inspectorAction','Confirm')=='true'
        wait(lambda:a.poll() is not None and not state()['infoLoaded'],'Confirmed quit missed the fixture',4)
        print('PASS: inspector cancellation, ordinary close and confirmed force quit')
        assert 'Binding loop' not in (base/'shell.log').read_text()
        print('PASS: presentation dismisses inspector, blocks reopening and client exit releases it')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_PANEL_TITLE"):
        wait(lambda:state()["snapReady"]==2,"Missing clients")
        command('panelTitle')
        wait(lambda:state().get('taskBox'),'Missing tasks')
        wait(lambda:(state().get('titleBox') or {}).get('visible'),lambda:(state()['titleBox'],state()['dockEnabled']),3)
        for proc,title in ((a,'Context A'),(b,'Context B')):
            ctl('repl','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+window(proc)['address'])+')}))')
            wait(lambda:state().get('titleText')==title,lambda:state().get('titleText'),4)
        s=state()
        assert s['dockEnabled']
        assert s['titleBox']['x']+s['titleBox']['w']<=s['taskBox']['x']
        long_title='LongTitle'*32
        extra=launch(['kitty','--class','org.hics.LongTitle','--title',long_title,'sleep','60'])
        wait(lambda:window(extra),'Missing long title client')
        ctl('repl','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+window(extra)['address'])+')}))')
        wait(lambda:(s:=state())['titleText']==long_title and s['titleElided'] and s['taskBox']['x']>s['titleBox']['x']+s['titleBox']['w'],'Long title not elided')
        assert 'Binding loop' not in (base/'shell.log').read_text()
        command('hideTitle')
        wait(lambda:not state()['titleBox'],'Disabled title still loaded',3)
        print('PASS: active window title with dock, adjacent tasks and removal')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_TASK_OVERFLOW"):
        for i in range(9):
            launch(['kitty','--class','org.hics.Overflow'+str(i),'sleep','90'])
        wait(lambda:state()["snapReady"]==11,"Missing clients")
        command('panelTasks')
        wait(lambda:state().get('taskBox'),'No task widget')
        command('lastTask')
        wait(lambda:state().get('offset',0)>0,lambda:[state().get(k) for k in ('offset','viewportWidth','taskLeft','taskWidth','taskBox')],5)
        s=state()
        print('Overflow',s['offset'],s['viewportWidth'],s['taskLeft'],s['taskWidth'],flush=True)
        assert s['offset']<=s['taskLeft']<=s['offset']+s['viewportWidth']-s['taskWidth']+1
        def check_targets(s):
            left,right=s['taskBounds']
            targets=s['taskTargets']
            assert 0<len(targets)<=11,(len(targets),left,right)
            for t in targets:
                assert left-1<=t['x']<t['x']+t['w']<=right+1,t
                assert abs(t['h']-s['taskHeight']*s['panelScale'])<=1,t
            assert abs(max(t['w'] for t in targets)-s['taskWidth']*s['panelScale'])<=1
        assert len(s['taskTargets'])<11
        check_targets(s)
        box=s['taskBox']
        y=box['y']+box['h']/2
        move(box['x']+s['taskLeft']+s['taskWidth']/2,y)
        send(pointer,'wheel 0 -1')
        wait(lambda:state()['offset']<s['offset'],'Wheel ignored',3)
        assert state()['taskLeft']==s['taskLeft']
        before=state()
        stride=s['taskLeft']/10
        move(before['taskBox']['x']+8*stride+(stride+s['taskWidth'])/2,y)
        send(pointer,'wheel 0 -1')
        wait(lambda:state()['offset']<before['offset'],'Wheel ignored between buttons',3)
        assert state()['taskLeft']==s['taskLeft']
        command('firstTask')
        wait(lambda:state()['offset']==0 and state()['taskLeft']==0,'First group hidden')
        command('compactTasks')
        wait(lambda:state()['panelScale']<1,'Panel did not shrink')
        wait(lambda:(v:=state())['taskTargets'] and abs(v['taskTargets'][0]['h']-v['taskHeight']*v['panelScale'])<=1,'Unscaled target')
        check_targets(state())
        command('largeTasks')
        wait(lambda:state()['panelScale']>1,'Panel did not grow')
        wait(lambda:(v:=state())['taskTargets'] and abs(v['taskTargets'][0]['h']-v['taskHeight']*v['panelScale'])<=1,'Unscaled enlarged target')
        check_targets(state())
        print('PASS: visible and scaled panel targets')
        print('PASS: overflow navigation without changing focus and active group reveal')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_TASK_GROUPS"):
        command('panelTasks')
        def groups():return json.loads(ipc('groupState'))
        wait(lambda:len(groups()['bar'])==2,'Missing two initial groups')
        c=launch(['kitty','--class','org.hics.Context','sleep','100'])
        wait(lambda:len(groups()['bar'][0][1])==2,'Second window did not join the first app')
        original=groups()
        a.terminate()
        wait(lambda:window(a) is None and all(a.pid not in pids for key,pids in groups()['bar']),'First client remained')
        expected=[[original['bar'][0][0],[c.pid]],original['bar'][1]]
        wait(lambda:groups()['bar']==expected and groups()['dock']==expected,lambda:('Reordered surviving groups',groups()),3)
        assert groups()['shared']
        for p in (b,c,b):
            ctl('repl','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+window(p)['address'])+')}))')
            wait(lambda:json.loads(ctl('-j','activewindow')).get('pid')==p.pid,'Focus failed')
            wait(lambda:state()['groupActive']==(0 if p is c else -1),'Shell lost focus')
            assert groups()['same'],'Focus rebuilt unchanged window groups'
        dock=base/'config/hics/dock.json'
        dock.write_text('{"enabled":false}')
        wait(lambda:not groups()['dock'] and groups()['bar']==expected,'Disabling dock affected panel')
        d=launch(['kitty','--class','org.hics.Context','sleep','60'])
        wait(lambda:len(groups()['bar'][0][1])==2,'Panel stopped tracking new clients')
        dock.write_text('{"enabled":true}')
        wait(lambda:groups()['shared'] and len(groups()['dock'])==2,'Dock did not rejoin panel')
        (base/'config/hics/taskbar.json').write_text(json.dumps({'order':[expected[1][0],expected[0][0]]}))
        wait(lambda:groups()['bar'][0][1]==[b.pid] and groups()['shared'],'Explicit order did not win')
        shortcut=base/'user-data/applications/org.hics.Late.desktop'
        shortcut.write_text('[Desktop Entry]\nType=Application\nName=Late fixture\nExec=kitty\nStartupWMClass=org.hics.ContextB\n')
        wait(lambda:any(key=='org.hics.Late' and pids==[b.pid] for key,pids in groups()['dock']),
             'Installing an app did not refresh the startup class',5)
        shortcut.unlink()
        wait(lambda:groups()['bar'][0]==expected[1] and groups()['shared'],'Removing the shortcut left a stale entry')
        print('PASS: shared groups, stable first-client exit, focus changes, disabled dock, reordering and catalogue reload')
        raise SystemExit(0)
    if os.environ.get('HICS_TEST_PANEL_LAUNCH'):
        wait(lambda:state()['snapReady']==2,'Missing launch clients')
        command('testTerminal')
        command('panelTasks')
        wait(lambda:state().get('taskBox') and state()['taskBox']['visible'],'Missing task')
        box=state()['taskBox']
        x,y=box['x']+box['w']/2,box['y']+box['h']/2
        move(x,y)
        wait(lambda:state()['captures']>0,'Missing hover on panel task',5)
        click(x,y,273)
        wait(lambda:state()['taskOpen'],'Menu not open')
        for code in (102,108,28):
            send(keyboard,f'key {code} 1')
            send(keyboard,f'key {code} 0')
        def verify_launch():
            wait(lambda:marker.exists() and marker.stat().st_size,'Did not launch terminal')
            actual=json.loads(marker.read_text())
            assert actual==[str(work),str(bindir/'hics-test-terminal'),'--fixture',str(shell/'assets/wrap_term_launch.sh'),
                            '/bin/true','two words','Context fixture'],actual
            marker.unlink()
        verify_launch()
        wait(lambda:not state()['taskOpen'],'Menu stayed open')
        command('middleOff')
        wait(lambda:state()['middleClick']=='none','Middle button not disabled')
        click(x,y,274)
        command('middleLaunch')
        wait(lambda:state()['middleClick']=='launch','Middle button not enabled')
        assert window(a) and not marker.exists()
        click(x,y,274)
        verify_launch()
        assert window(a)
        print('PASS: panel menu and configured middle click use terminal, working directory and desktop arguments')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_PANEL_FOCUS"):
        group=[a]+[launch(['kitty','--class','org.hics.Context','--title','Panel '+str(i),
                          '-o','confirm_os_window_close=0','sleep','100']) for i in range(4)]
        wait(lambda:state()['snapReady']==len(group)+1,'Missing panel focus clients')
        command('panelTasks')
        wait(lambda:(s:=state()).get('groupSize')==len(group) and s['taskBox']['visible']
             and min(s['taskBox']['w'],s['taskBox']['h'])>0,'Missing panel tasks')
        box=state()['taskBox']
        x,y=box['x']+box['w']/2,box['y']+box['h']/2
        move(x,y)
        wait(lambda:state()['captures']>0,lambda:('Missing hover on panel task',box,state()['taskBox'],ctl('-j','cursorpos')),5)
        click(x,y,273)
        wait(lambda:state()['taskOpen'],'Menu not open')
        def tap(key):
            send(keyboard,f'key {key} 1')
            send(keyboard,f'key {key} 0')
        tap(107)
        wait(lambda:state()['taskFocus']==4,'End did not focus the last row')
        tap(103)
        wait(lambda:state()['taskFocus']==3,'Up did not focus the fourth row')
        for _ in range(4):tap(106)
        before=state()['taskPids']
        def remove(pid):
            next(p for p in group if p.pid==pid).terminate()
            wait(lambda:pid not in state()['taskPids'],'Closed window remained in list')
        remove(before[1])
        wait(lambda:state()['taskFocus']==2,lambda:('Earlier row',state()['taskFocus'],state()['taskPids'],state()['taskOpen']),3)
        remove(before[3])
        wait(lambda:state()['taskFocus']==2,'Closing the focused row lost its neighbour',3)
        remove(before[4])
        wait(lambda:state()['taskFocus']==1,'Closing the last row lost its predecessor',3)
        tap(28)
        wait(lambda:not state()['taskOpen'] and json.loads(ctl('-j','activewindow')).get('pid')==before[2],
             'Enter did not activate the surviving window',4)
        assert sorted(state()['taskPids'])==sorted([before[0],before[2]])
        print('PASS: closing earlier, selected and final rows preserves keyboard focus and clears the close action')
        # Leave the group with its second window most recently focused. A
        # background middle click should target the same window a click would open.
        ref=json.dumps("address:"+window(b)["address"])
        ctl("repl",'hl.dispatch(hl.dsp.focus({window=hl.get_window('+ref+')}))')
        wait(lambda:state()['groupActive']==-1 and json.loads(ctl('-j','activewindow')).get('pid')==b.pid,
             'The group did not lose focus')
        box=state()['taskBox']
        click(box['x']+box['w']/2,box['y']+box['h']/2,274)
        wait(lambda:len(state()['taskPids'])==1,lambda:('Middle click did not close a window',state()['taskPids'],state()['taskBox'],box),4)
        assert state()['taskPids']==[before[0]],('Closed the wrong background window',before,state()['taskPids'])
        print('PASS: middle click closes the most recent window of an inactive task group')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_PANEL_TASKS"):
        for i in range(11):
            launch(['kitty','--class','org.hics.Context','--title','Panel '+str(i),'sleep','120'])
        wait(lambda:state()["snapReady"]==13,"Missing clients")
        command('panelTasks')
        wait(lambda:state().get('taskBox') and state()['taskBox']['visible'],lambda:str(state().get('taskBox')),5)
        s=state()
        print('Task box',s['taskBox'],s['groupSize'],flush=True)
        assert s['groupSize']==12 and not s['menuRows']
        box=s['taskBox']
        x,y=box['x']+box['w']/2,box['y']+box['h']/2
        move(x,y)
        wait(lambda:state()['captures']>0,'Hover failed',4)
        click(x,y,273)
        wait(lambda:state()['taskOpen'],'Right click did not open window list',4)
        wait(lambda:state().get('menuLabel'),'Missing title')
        original=state()['menuLabel']
        command('privateScreen')
        wait(lambda:state().get('menuLabel') in ('Окно 1','Window 1'),lambda:state().get('menuLabel'),3)
        command('publicScreen')
        wait(lambda:state().get('menuLabel')==original,'Title not restored')
        print('Menu',state()['taskScroll'],flush=True)
        wait(lambda:(g:=state()['taskScroll']) and 0<g[0]<g[1],'Menu not scrollable',3)
        def menu_key(code):
            send(keyboard,f'key {code} 1')
            send(keyboard,f'key {code} 0')
        menu_key(107)
        wait(lambda:state()['taskScroll'][2]>0,'End did not reveal the last window',3)
        menu_key(104)
        wait(lambda:state()['taskScroll'][2]==0,'Page Up did not return to top',3)
        menu_key(109)
        wait(lambda:state()['taskScroll'][2]>0,'Page Down did not scroll',3)
        menu_key(102)
        wait(lambda:state()['taskScroll'][2]==0,'Home did not reveal the header',3)
        move(x,300)
        send(pointer,'wheel 0 1')
        wait(lambda:state()['taskScroll'][2]>0,'Menu did not scroll',4)
        escape()
        wait(lambda:not state()['taskOpen'] and not state()['menuRows'],lambda:(state()['taskOpen'],state()['menuRows'],state()['taskScroll']),4)
        click(x,y,273)
        wait(lambda:state()['taskOpen'] and state()['taskScroll'][2]==0,'Reopen did not reset the list')
        escape()
        wait(lambda:not state()['taskOpen'],'Escape failed')
        seen=set()
        for _ in range(s['groupSize']):
            previous=state()['groupActive']
            click(x,y)
            wait(lambda:state()['groupActive'] not in (-1,previous),'Group click did not advance',3)
            current=state()['groupActive']
            assert current not in seen,('Repeated a window before completing the cycle',current,seen)
            seen.add(current)
        click(x,y,273)
        wait(lambda:state()['taskOpen'],'Could not reopen task menu')
        menu_key(107)
        wait(lambda:state()['taskScroll'][2]>0,'End did not reach last row')
        menu_key(105)
        menu_key(106)
        menu_key(28)
        wait(lambda:not state()['taskOpen'] and state()['groupActive']==s['groupSize']-1,
             lambda:('Enter missed the last window',state()['groupActive'],state()['taskOpen']),4)
        active=json.loads(ctl('-j','activewindow'))['address']
        click(x,y,273)
        wait(lambda:state()['taskOpen'],'Could not reopen for minimize')
        menu_key(107)
        wait(lambda:state()['taskScroll'][2]>0,'Last window unavailable')
        menu_key(106)
        menu_key(106)
        menu_key(28)
        wait(lambda:any(w['address']==active and w['workspace']['name'].startswith('special:hyprstack-minimized-')
                        for w in clients()),'Keyboard action did not minimize the selected client',4)
        print('PASS: horizontal navigation selects the real minimize action')
        print('PASS: panel menu Home, End, page scrolling and keyboard activation')
        print('PASS: group clicks reach every window once',len(seen))
        print('PASS: real panel hover, right click, bounded window list and Escape')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_PANEL_PREVIEW"):
        for i in range(6):
            launch(['kitty','--class','org.hics.Preview'+str(i),'sleep','90'])
        wait(lambda:state()["snapReady"]==8,"Missing task clients")
        command('showGroup')
        wait(lambda:(s:=state()).get('captures',0)>0 and s['strip']['y']>20,'No panel captures')
        s=state()
        print('Preview strip',s['strip'],'active captures',s['captures'],flush=True)
        assert s['captures']<8,'Offscreen windows still being captured'
        wait(lambda:(v:=state())['framesReady']==v['captures']>0,'Missing visible preview frames')
        strip=s['strip']
        if os.environ.get('HICS_TEST_NARROW_STRIP'):
            assert strip['w']==210 and s['captures']==1 and s['previewClose']['x']+s['previewClose']['w']<=strip['x']+strip['w'],s['previewClose']
        move(strip['x']+strip['w']/2,strip['y']+60)
        wait(lambda:state().get('panelOpen'),'Panel closed on hover',2)
        send(pointer,'wheel 0 1')
        wait(lambda:state().get('stripX',0)>0,lambda:{k:v for k,v in state().items() if k in ['strip','panelOpen','currentPanel','stripX','captures','popout']},4)
        wait(lambda:(v:=state())['framesReady']==v['captures']>0 and v['captures']<8,'Missing frames after wheel')
        command('emptyGroup')
        wait(lambda:not state()['panelOpen'] and not state()['captures'],'Empty group kept preview open')
        command('showGroup')
        wait(lambda:(s:=state()).get('captures',0)>0 and s.get('stripX')==0 and s['strip']['y']>20,'Reopen did not reset scrolling')
        target=state()['firstPreview']
        if os.environ.get('HICS_TEST_MIDDLE_CLOSE'):
            strip=state()['strip']
            click(strip['x']+100,strip['y']+65,274)
        else:
            button=state()['previewClose']
            click(button['x']+button['w']/2,button['y']+button['h']/2)
        def closed_target():
            remaining=clients()
            return len(remaining)==7 and all(w['address']!=target for w in remaining) and not state()['panelOpen'] and not state()['captures']
        wait(closed_target,'Preview did not close the selected window and release captures')
        print('PASS: bounded captures, wheel, empty group dismissal, reopen and targeted close')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_HISTORY_EDIT"):
        command('clipboard')
        wait(lambda:state()['historyCount']==4 and state()['clipboard'],'Missing history')
        command('editHistory:'+entries[0]['id'])
        wait(lambda:'too large' in state()['historyError'],'No editor limit warning')
        assert state()['draftLength']==0
        command('editHistory:'+entries[2]['id'])
        wait(lambda:state()['draftLength']==len(entries[2]['text']),'Cannot edit pinned text')
        escape()
        wait(lambda:state()['draftLength']==0 and state()['clipboard'],'Draft not cleared')
        command('editHistory:'+entries[2]['id'])
        command('duplicateText')
        send(keyboard,'modifiers 4')
        send(keyboard,'key 28 1');send(keyboard,'key 28 0')
        send(keyboard,'modifiers 0')
        wait(lambda:not state()['clipboard'] and state()['draftLength']==0,'Save and copy did not close')
        assert subprocess.check_output(['wl-paste','--no-newline'],env=env,timeout=4)==payload
        result=json.loads((history/'index.json').read_text())['entries']
        assert len(result)==3 and result[0]['id']==duplicate and result[0]['pinned']
        assert not (history/entries[2]['id']).exists()
        print('PASS: oversized text rejected, cancel clears draft, Ctrl+Enter copies and merges pinned entries')
        command('clipboard')
        wait(lambda:state()['clipboard'] and state()['historyCount']==3,'History not refreshed after edit')
        command('editHistory:'+entries[1]['id'])
        wait(lambda:state()['draftLength']==len(entries[1]['text']),'Cannot edit remaining entry')
        remaining=[e for e in result if e['id']!=entries[1]['id']]
        (history/'next.json').write_text(json.dumps(dict(entries=remaining)))
        (history/'next.json').replace(history/'index.json')
        wait(lambda:state()['historyCount']==2,'Deletion did not reach history')
        send(keyboard,'modifiers 4')
        send(keyboard,'key 28 1');send(keyboard,'key 28 0')
        send(keyboard,'modifiers 0')
        wait(lambda:'no longer exists' in state()['historyError'],'Stale edit was not rejected')
        assert state()['draftLength']==len(entries[1]['text'])
        assert json.loads((history/'index.json').read_text())['entries']==remaining
        assert subprocess.check_output(['wl-paste','--no-newline'],env=env,timeout=4)==payload
        print('PASS: deleting an entry during editing preserves the draft and leaves the clipboard unchanged')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_HISTORY_KEYS"):
        command('clipboard')
        wait(lambda:state().get('historyIndex')==0 and state()['historyCount']==3,'Private history missing')
        def press(code):
            send(keyboard,f'key {code} 1');send(keyboard,f'key {code} 0')
        press(108)
        wait(lambda:state().get('historyIndex')==1,'Down failed')
        original=state()['historyId']
        def publish(items):
            temp=history/'next.json'
            temp.write_text(json.dumps(dict(entries=items)))
            temp.replace(history/'index.json')
        new=dict(entries[0],id='a'*64,text='Fresh item',timestamp=int(time.time())+5)
        (history/new['id']).write_text(new['text'])
        publish([new,*entries])
        wait(lambda:state()['historyCount']==4,'Missed live insertion')
        wait(lambda:state().get('historyId')==original,'History lost selection after insertion',3)
        publish(entries)
        wait(lambda:state().get('historyIndex')==1 and state()['historyCount']==3,'Selection lost after removal')
        assert state()['historyId']==original
        press(109)
        wait(lambda:state().get('historyIndex')==2,'Page Down failed')
        press(104)
        wait(lambda:state().get('historyIndex')==0,'Page Up failed')
        command('searchHistory')
        wait(lambda:state()['filteredCount']==1 and state().get('historyId')==entries[0]['id'],'Search selection failed')
        press(96)
        wait(lambda:'wl-copy' in state()['historyError'],'Failed copy was not reported')
        assert state()['clipboard'] and (Path(env['HOME'])/'received').read_text()==entries[0]['text']
        script=copier.read_text()
        copier.write_text('#!/nonexistent/hics-copy-fixture\n')
        press(28)
        wait(lambda:not state()['historyBusy'] and 'wl-copy' in state()['historyError'],'Failed start left history busy')
        copier.write_text('#!/bin/sh\nexec sleep 20\n')
        press(28)
        wait(lambda:state()['historyBusy'],'Slow copy did not start')
        wait(lambda:not state()['historyBusy'] and 'wl-copy' in state()['historyError'],'Timeout did not release copy',8)
        assert state()['clipboard']
        copier.write_text(script)
        (Path(env['HOME'])/'allow-copy').touch()
        press(28)
        wait(lambda:not state()['clipboard'] and not state().get('historyId'),'Successful retry did not close history')
        print('PASS: keypad Enter, nonzero copy exit, start failure, timeout and successful retry')
        print('PASS: history insertion, removal, paging, filtering and dismissal')
        copier.unlink()
        command('clipboard')
        wait(lambda:state().get('historyIndex')==0,'Reopen lost selection')
        command('searchHistory')
        wait(lambda:state().get('historyId')==entries[0]['id'],'Search failed after reopening')
        press(96)
        wait(lambda:not state()['clipboard'],'Real wl-copy did not close the drawer')
        pasted=subprocess.check_output(['wl-paste','--no-newline'],env=env,text=True,timeout=4)
        assert pasted==entries[0]['text'],'Unexpected nested clipboard contents'
        print('PASS: real wl-copy and wl-paste round trip in the nested session')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_WIDGETS"):
        def widget(name):
            sample=json.loads(ipc('widget',name))
            if sample and name.endswith('WidgetReveal'):
                assert sample['fits'],(name,sample)
                if sample['progress'] in (0,1):
                    assert not sample['sampling'],(name,sample)
            return sample
        def right(box):click(box['x']+box['w']/2,box['y']+box['h']/2,273)
        def screenshot(name):subprocess.run(['grim',str(base/(name+'.png'))],env=env,check=True)
        move(400,310)
        command('weatherMoscow')
        command('dashboard')
        wait(lambda:widget('dashboardCard_cloud') and widget('dashboardCard_cloud')['visible'],'dashboard not ready')
        wait(lambda:json.loads(ipc('weatherState'))[4]>0,lambda:ipc('weatherState'),30)
        wait(lambda:widget("dashboardCard_cloud")["y"]<640,"wait for dashboard animation")
        for key in ['cloud','speed','clock','calendar','queue_music','person']:
            card=widget('dashboardCard_'+key)
            print(key,card,flush=True)
            right(card)
            wait(lambda:widget('dashboardWidgetReveal')['progress']==1,lambda:ipc('widget','dashboardWidgetReveal'),3)
            screenshot(key)
            if key=='cloud':
                # An arriving primary forecast replaces the fallback ListView model.
                wait(lambda:not json.loads(ipc('weatherState'))[3],lambda:ipc('weatherState'),40)
                strip=widget('forecastHours')
                print('hours',strip,flush=True)
                x,y=strip['x']+strip["w"]*.55,strip['y']+strip['h']/2
                move(x,y);send(pointer,'wheel 0 1')
                wait(lambda:widget('forecastHours')['offset']>0,'forecast wheel',3)
                start=widget('forecastHours')['offset']
                send(pointer,'button 272 1')
                for i in range(1,11):move(x-i*24,y)
                send(pointer,'button 272 0')
                wait(lambda:widget('forecastHours')['offset']>start,lambda:widget('forecastHours'),3)
            escape()
            wait(lambda:widget('dashboardWidgetReveal')['progress']==0,lambda:ipc('widget','dashboardWidgetReveal'),3)
        command('close')
        move(400,310)
        command("enableCorner")
        move(1278,2 if state()["bottomBar"] else 898)
        wait(lambda:state()['quick'] and state()['quick']['visible'],'quick actions')
        wait(lambda:state()['quick']['x']<1100,'control panel opening')
        right(state()['quick'])
        wait(lambda:widget('controlWidgetReveal')['progress']==1,'control reveal',3)
        screenshot('control')
        print('PASS: dashboard and center widget reveals',flush=True)
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_WEATHER_LIVE"):
        for action, primary, backup in [('weatherMoscow','open-meteo','wttr.in'),
                ('weatherMet','met.no','wttr.in'),('weatherSwap','wttr.in','met.no')]:
            command(action)
            def loaded():
                current=json.loads(ipc('weatherState'))
                return current if current[:2]==[primary,backup] and not current[3] else None
            result=wait(loaded,lambda:ipc('weatherState'),40)
            print(result,flush=True)
            assert result[2] in [primary,backup] and result[4]>0 and not result[5] and result[6]=='55.7558,37.6173'
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_RESUME"):
        command('enableWeather')
        requests=int(ipc('weatherRequests'))
        result=json.loads(ipc('wake'))
        assert result[:4]==[True,['live'],0,True],result
        wait(lambda:int(ipc('weatherGeneration'))==result[4]+1,'Expected one forecast refresh')
        assert int(ipc('weatherRequests'))>requests
        wait(lambda:ipc('checkDimmer')=='true','Expected backlight refresh and preserved software dimming',5)
        assert int(ipc('weatherGeneration'))==result[4]+2  # one more change when disabling weather
        print('PASS: simulated resume checks deadlines, midnight forecast, backlight and dimming',flush=True)
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_CALENDAR"):
        command('dashboard')
        wait(lambda:state()['aligned'],'Calendar not ready')
        def check(year,month,day):
            wait(lambda:json.loads(ipc('calendar'))==[year,month,day],lambda:ipc('calendar'),4)
            print('PASS: calendar',year,month+1,day,flush=True)
        check(2026,11,19)
        time.sleep(.65)
        grid=json.loads(ipc('widget','calendarDates'))
        move(grid['x']+grid['w']/2,grid['y']+grid['h']/2)
        send(keyboard,'modifiers 5')  # Shift + Control in the fixture US keymap
        send(pointer,'wheel 0 1')
        send(keyboard,'modifiers 0')
        check(2027,11,0)
        command('today');check(2026,11,19)
        command('date:[2026,11,21]');check(2026,11,21)
        command('date:[2026,11,31]');check(2026,11,31)
        command('date:[2027,0,1]');check(2027,0,1)
        command('browse');check(2027,4,0)
        command('date:[2027,1,1]');check(2027,4,0)
        command('today');check(2027,1,1)
        raise SystemExit(0)
    if any(os.environ.get(key) for key in ("HICS_TEST_WINDOW_ROLES","HICS_TEST_PIP_SWITCH","HICS_TEST_PIP_GEOMETRY")):
        wait(lambda:state()["snapReady"]==2,"No shell clients")
        def pip():
            p=launch(['kitty','--class','org.hics.PiP','--title','Picture-in-Picture','sleep','60'])
            wait(lambda:window(p)['pinned'],'Not pinned')
            return p
        p=pip()
        def move_pip(p,x=710,y=430,width=420,height=280):
            ctl('repl','local w=hl.get_window('+json.dumps('address:'+window(p)['address'])+');hl.dispatch(hl.dsp.window.resize({window=w,x=%d,y=%d,relative=false}));hl.dispatch(hl.dsp.window.move({window=w,x=%d,y=%d,relative=false}))'%(width,height,x,y))
        move_pip(p)
        if os.environ.get("HICS_TEST_PIP_GEOMETRY"):
            path=base/'config/hics/pip-geometry.json'
            def saved():
                return json.loads(path.read_text()) if path.exists() else {}
            def rect(process):
                client=window(process)
                return client['at'],client['size']
            first=([710,430],[420,280])
            second=([65,120],[360,240])
            wait(lambda:saved().get("x")==710,"First PiP wasn't saved")
            other=pip()
            wait(lambda:rect(other)==first,"New PiP didn't inherit last geometry")
            move_pip(other,65,120,360,240)
            wait(lambda:saved().get("x")==65,"Second PiP wasn't saved")
            stamp=path.stat().st_mtime_ns
            time.sleep(2.2)  # Observe two full sampling periods with both clients stationary.
            assert stamp==path.stat().st_mtime_ns,("Idle PiPs rewrote geometry",saved())
            assert ctl('reload')=='ok'
            wait(lambda:ctl('repl','return type(hyprstack_layouts)')=='table','No layouts after reload')
            time.sleep(1.2)
            assert rect(p)==first and rect(other)==second,(rect(p),rect(other))
            assert stamp==path.stat().st_mtime_ns
            p.terminate();p.wait(timeout=4)
            wait(lambda:not window(p),'First PiP still mapped')
            assert saved()['x']==65,"Closing unchanged PiP overwrote newer position"
            print("PASS: stationary PiPs keep independent positions across reload without idle writes")
            def resize_output(width,height):
                resize_nested_compositor(compositor.pid,width,height)
                wait(lambda:json.loads(ctl('-j','monitors'))[0]['width']==width,'Nested resize failed',3)
            move_pip(other)
            wait(lambda:saved().get("x")==710,"PiP move wasn't saved")
            stamp=path.stat().st_mtime_ns
            small=([390,250],[420,280])
            resize_output(960,720)
            wait(lambda:rect(other)==small,lambda:("Lost PiP corner after shrink",rect(other)),3)
            time.sleep(1.2)
            assert stamp==path.stat().st_mtime_ns,"Temporary screen change replaced PiP preference"
            other.terminate();other.wait(timeout=4)
            wait(lambda:not window(other),'Second PiP still mapped')
            other=pip()
            wait(lambda:rect(other)==small,lambda:("New PiP lost corner on smaller screen",rect(other)),3)
            resize_output(1280,900)
            wait(lambda:rect(other)==first,lambda:("Lost PiP corner after grow",rect(other)),3)
            print("PASS: PiP follows the nearest edges on resize and reopen")
            ctl("repl",'hyprstack_layouts.set_mode("tiling",false)')
            move_pip(other,80,100,1120,700)
            wait(lambda:saved().get("width")==1120,"Large PiP wasn't saved")
            resize_output(960,720)
            def scaled_to_fit():
                left,top,right,bottom=json.loads(ctl('-j','monitors'))[0]['reserved']
                (x,y),(width,height)=rect(other)
                return (x>=left and y>=top and x+width<=960-right and y+height<=720-bottom
                        and abs(width-min(960-left-right,(720-top-bottom)*1.6))<=2
                        and abs(height-width/1.6)<=1)
            wait(scaled_to_fit,lambda:("PiP aspect ratio or work area changed",rect(other)),3)
            time.sleep(1.2)
            assert saved()['width']==1120,"Shrinking the display discarded preferred size"
            resize_output(1280,900)
            wait(lambda:rect(other)==([80,100],[1120,700]),lambda:("Lost large PiP size",rect(other)),3)
            print("PASS: oversized PiP scales proportionally and restores in tiling mode")
            def memory(enabled):
                result=subprocess.run(['python3',str(shell/'assets/layout_controls.py'),'save'],
                    input=json.dumps({'pipRemember':enabled}),env=env,capture_output=True,text=True,timeout=10)
                assert result.returncode==0 and json.loads(result.stdout)['pipRemember']==enabled,(result.stdout,result.stderr)
            memory(False)
            stamp=path.stat().st_mtime_ns
            move_pip(other)
            wait(lambda:rect(other)==first,"Cannot move PiP with memory disabled")
            time.sleep(1.2)
            other.terminate();other.wait(timeout=4)
            wait(lambda:not window(other),'Disabled-memory PiP still mapped')
            other=pip()
            time.sleep(.5)
            assert rect(other)!=([80,100],[1120,700]),"Disabled memory overrode application placement"
            assert path.stat().st_mtime_ns==stamp,"Disabling memory still wrote to disk"
            memory(True)
            move_pip(other,65,120,360,240)
            wait(lambda:saved().get("x")==65,"PiP memory did not resume")
            print("PASS: changing PiP memory through the settings helper takes effect live")
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_PIP_SWITCH"):
            def special():
                return json.loads(ctl('-j','monitors'))[0]['specialWorkspace']['name']
            def focused(client):
                return json.loads(ctl('-j','activewindow')).get('pid')==client.pid
            wait(lambda:window(p)['at']==[710,430] and state()['snapReady']==3,'PiP not ready')
            time.sleep(.5)  # Let the opening and move animations settle before hit testing.
            click(400,350)
            wait(lambda:focused(b),'Context B not focused')
            click(900,550)
            wait(lambda:focused(p),'PiP not focused')
            assert special()=='special:music'
            assert window(p)['workspace']['type']=='normal'
            for target in (b,p,b):
                command('switch')
                wait(lambda:state()['switching'],'Switcher did not open')
                command('acceptSwitch')
                wait(lambda:focused(target),'Wrong switch target')
                assert special()=='special:music', 'Switch hid special workspace'
            pip_window=window(p)
            ctl('repl','hyprstack_layouts.overview_activate('+json.dumps(pip_window['address'])+','+
                json.dumps(pip_window['stableId'])+',1,"WAYLAND-1")')
            wait(lambda:focused(p),'Overview did not focus PiP')
            assert special()=='special:music'
            print('PASS: switching to and from pinned PiP preserves special desktop')
            raise SystemExit(0)
        time.sleep(1.4)
        rect=lambda p:(window(p)['at'],window(p)['size'])
        expected=rect(p)
        path=base/'config/hics/pip-geometry.json'
        assert expected==([710,430],[420,280]) and path.exists()
        p.terminate();p.wait(timeout=4)
        wait(lambda:not window(p),'Old window still mapped')
        assert json.loads(path.read_text())["width"]==420
        assert ctl('reload')=='ok'
        wait(lambda:ctl('repl','return type(hyprstack_layouts)')=='table','No layouts after reload')
        p=pip()
        time.sleep(.5)
        print("PiP after reload",rect(p),flush=True)
        assert rect(p)==expected
        ctl("repl",'hyprstack_layouts.set_mode("tiling",false)')
        helper=launch(['python3','-c','import gi;gi.require_version("Gtk","3.0");from gi.repository import Gtk;w=Gtk.Window(title="Fixed");w.set_default_size(360,220);w.set_resizable(False);w.show_all();Gtk.main()'],{'GDK_BACKEND':'wayland'})
        def aux(p):
            w=window(p)
            return ctl("repl",'return hl.plugin.hyprbars.animate_window("'+w["address"]+'","'+w["stableId"]+'","auxiliary")')
        time.sleep(.5)
        print("Fixed",aux(helper),window(helper)['floating'],rect(helper),"normal",aux(a),flush=True)
        assert aux(helper)=='true' and aux(a)=='false'
        for mode in ('scrolling','stacking','canvas','tiling'):
            assert ctl("repl",'return hyprstack_layouts.set_mode("'+mode+'",false)')=='true'
            time.sleep(.45)
            assert window(helper)['floating'] and window(helper)['size']==[360,220],(mode,rect(helper))
            print("PASS",mode,flush=True)
        # Simulated metadata only, not a launch of Steam or PortProton.
        for app,title,expected_float in (('steam','Friends List',True),('PortProton','Загрузка',True),('steam','Steam',False)):
            probe=launch(['kitty','--class',app,'--title',title,'sleep','60'])
            wait(lambda:window(probe)['floating']==expected_float,lambda:(app,title,window(probe)))
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_OSD"):
        # Wait for the startup suppression timer even on a slow first frame.
        def ready_for_osd():
            command("osdTest")
            command("osdMic")
            command("micVolume")
            return state()["indicator"][0]
        wait(ready_for_osd, "OSD did not finish starting")
        command("osdOff")
        command("osdTest")
        for event in ("brightness", "micVolume", "micMute"):
            command(event)
            assert state()["indicator"] == [False, ""], event
        command("osdMic")
        command("micVolume")
        assert state()["indicator"] == [True, "sourceVolume"]
        command("osdOff")
        assert state()["indicator"] == [False, ""]
        command("osdTest")
        command("osdMic")
        command("micMute")
        assert state()["indicator"][0]
        wait(lambda: not state()["indicator"][0], "OSD did not close")
        print("PASS OSD filtering, disable and timeout")
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_INVALID_SETTINGS"):
        wait(lambda:state()["snapReady"]==2,"No clients")
        folder=base/'config/hics'
        def probe():return json.loads(ipc('configProbe'))
        (folder/'layouts.json').write_text('{"mode":')
        (folder/'workspaces.json').write_text('{"count":3.9}')
        (folder/'dock.json').write_text('{"enabled":true,"lift":"broken","iconSize":51}')
        wait(lambda:probe()==[False,'stacking',3,51,28,'ab','ab'],lambda:probe())
        (folder/'layouts.json').write_text('{"mode":"tiling"}')
        (folder/'workspaces.json').write_text('{"count":"broken"}')
        (folder/'dock.json').write_text('{"enabled":true,"lift":32,"iconSize":42}')
        wait(lambda:probe()==[False,'tiling',10,42,32,'ab','ab'],lambda:probe())
        print('PASS: stale window ID, malformed config and subsequent live updates')
        raise SystemExit(0)
    def settled(process):
        w=window(process)
        return json.loads(ctl('repl','return hl.plugin.hyprbars.animate_window('+json.dumps(w['address'])+','+json.dumps(w['stableId'])+',"geometry-state")'))['settled']
    if os.environ.get("HICS_TEST_SPECIAL_IDS"):
        def ids():return json.loads(ipc('desktopIds'))
        wait(lambda:ids().get("ordinary")==[1],lambda:ids(),4)
        ctl("repl",'hl.dispatch(hl.dsp.focus({workspace="special:Музыка🎵"}))')
        c=launch(["kitty","--class","org.hics.Music","sleep","90"])
        d=launch(["kitty","--class","org.hics.Player","sleep","90"])
        wait(lambda:settled(c) and settled(d),'Special clients did not settle')
        def snapshot():return json.loads(ctl('repl','return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))
        special=snapshot()['workspace']
        assert special<0 and window(c)['workspace']['name']=='special:Музыка🎵',special
        def captures(*clients):
            expected={window(proc)['address'] for proc in clients}
            wait(lambda:{r['address'] for r in ids()['rects']}==expected,lambda:(expected,ids()),4)
        captures(c,d)
        def check_home(minimized):
            view=ids()
            return (view.get('ordinary')==[1] and view['homes'].get(str(c.pid),[])[:3]==[special,minimized,2]
                    and view['homes'].get(str(d.pid),[])[:3]==[special,False,2])
        wait(lambda:check_home(False),lambda:(special,ids()),4)
        w=window(c)
        def action(name):
            ctl('eval','hyprstack_layouts.action('+','.join(json.dumps(v) for v in (name,w['address'],w['stableId']))+')')
        action('minimize')
        wait(lambda:window(c)['workspace']['name'].startswith('special:hyprstack-minimized-'),'Minimize failed')
        wait(lambda:check_home(True),lambda:(special,ids()),4)
        captures(d)
        ctl('repl','hl.dispatch(hl.dsp.workspace.toggle_special("Музыка🎵"))')
        wait(lambda:snapshot()['workspace']==1 and check_home(True),lambda:ids(),4)
        action('activate')
        wait(lambda:snapshot()['workspace']==special and check_home(False),lambda:ids(),4)
        captures(c,d)
        print('PASS: picker excludes minimized windows and follows Unicode special desktops')
        print('PASS: panel and overview agree on Unicode special desktop before, during and after minimize')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_MENU_KEYS"):
        wait(lambda:state()["snapReady"]==2 and settled(a),"No settled clients")
        def open_title_menu():
            x,y=window(a)["at"]
            click(x+100,y-16,273)
            wait(lambda:state()["menu"],"Title menu did not open")
        open_title_menu()
        if os.environ.get("HICS_TEST_MENU_PRIVACY"):
            wait(lambda:state().get('menuTitle')=='Context A','Could not read the public title')
            command('privateScreen')
            wait(lambda:(s:=state())['privateScreen'] and s['menu'] and s['menuTitle'] not in ('','Context A'),
                 lambda:('Unmasked title on private screen',state().get('menuTitle')),2)
            private=state()['menuTitle']
            escape()
            wait(lambda:not state()['menu'],'Menu did not close')
            open_title_menu()
            assert state()['menuTitle']==private
            command('publicScreen')
            wait(lambda:state()['menuTitle']=='Context A','Title did not return after presentation')
            escape()
            wait(lambda:not state()['menu'],'Escape failed')
            print('PASS: title menu masks the title live and on reopen, preserving its actions')
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_MENU_SPECIAL"):
            ctl("repl",'hl.dispatch(hl.dsp.focus({workspace="special:music"}))')
            wait(lambda:json.loads(ctl('-j','monitors'))[0]['specialWorkspace']['name']=='special:music','Special workspace missing')
            wait(lambda:not state()["menu"],"Title menu survived special desktop activation",3)
            print("PASS: title menu closes on special workspace activation")
            raise SystemExit(0)
        origin=window(a)["workspace"]["id"]
        ctl("repl",'hl.dispatch(hl.dsp.focus({workspace="2"}))')
        wait(lambda:json.loads(ctl("-j","activeworkspace"))["id"]==2,"Desktop did not change")
        wait(lambda:not state()["menu"],"Title menu survived desktop change",3)
        ctl("repl",f'hl.dispatch(hl.dsp.focus({{workspace="{origin}"}}))')
        wait(lambda:json.loads(ctl("-j","activeworkspace"))["id"]==origin and settled(a),"Return failed")
        open_title_menu()
        for code,action in [(107,"close"),(15,"keep-above"),(109,"close"),(104,"keep-above")]:
            send(keyboard,f"key {code} 1")
            send(keyboard,f"key {code} 0")
            wait(lambda:state()["focusedAction"]=="windowAction_"+action,lambda:(code,state()["focusedAction"]),3)
        send(keyboard,"modifiers 1")
        send(keyboard,"key 15 1")
        send(keyboard,"key 15 0")
        send(keyboard,"modifiers 0")
        wait(lambda:state()["focusedAction"]=="windowAction_close","Shift+Tab escaped the menu")
        escape()
        wait(lambda:not state()["menu"],"Escape failed")
        open_title_menu()
        ref=json.dumps("address:"+window(a)["address"])
        ctl("repl",'hl.dispatch(hl.dsp.window.move({window=hl.get_window('+ref+'),workspace="2",follow=false}))')
        wait(lambda:window(a)["workspace"]["id"]==2,"Window did not move")
        wait(lambda:not state()["menu"],"Menu still controls a window on another desktop")
        assert json.loads(ctl("-j","activeworkspace"))["id"]==origin
        print("PASS: title menu workspace change, window move, Tab wrap, Page Down, Page Up and Escape")
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_OVERVIEW_RETRY"):
        wait(lambda:state()["snapReady"]==2,"No clients")
        command('openOverview')
        wait(lambda:state()['nativeOverview'] and len(state()['overviewWindows'])==2,'Overview not ready')
        selected=state()['overviewAddress']
        ctl('repl',"""local l=hyprstack_layouts
            local original=l.overview_snapshot
            l.testFailures=0
            l.overview_snapshot=function(name)
                l.testFailures=l.testFailures+1
                if l.testFailures<=2 then return '{' end
                return original(name)
            end""")
        command('refreshOverview')
        wait(lambda:int(ctl('repl','return hyprstack_layouts.testFailures'))>=3,'Transient invalid snapshots were not retried',3)
        assert state()['nativeOverview'] and state()['overviewAddress']==selected
        ctl('repl',"""local l=hyprstack_layouts
            l.testFailures=0
            l.overview_snapshot=function() l.testFailures=l.testFailures+1;return '{' end""")
        command('refreshOverview')
        wait(lambda:not state()['overview'],'Persistent errors left overview open',3)
        assert ctl('repl','return hyprstack_layouts.testFailures')=='3'
        print('PASS: two incomplete snapshots preserve selection, three close overview')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_OVERVIEW_RESIZE"):
        wait(lambda:state()["snapReady"]==2,"No clients")
        command('openOverview')
        wait(lambda:state()['nativeOverview'] and len(state()['overviewWindows'])==2,"Overview not ready")
        selected=state()['overviewAddress']
        time.sleep(.65)
        for width,height in [(960,720),(1280,900)]:
            resize_nested_compositor(compositor.pid,width,height)
            wait(lambda:json.loads(ctl('-j','monitors'))[0]['width']==width,'Nested resize failed',3)
            wait(lambda:state()['overviewSize']==[width,height],lambda:('Stale overview geometry',state()['overviewSize']),3)
            assert state()['overviewAddress']==selected and state()['nativeOverview']
        escape()
        wait(lambda:not state()['overview'],'Overview did not close')
        print('PASS: overview tracks output resize and preserves selected client')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_OVERVIEW_MODE"):
        wait(lambda:state()["snapReady"]==2,"No clients")
        for mode in ("tiling","scrolling","stacking","stacking"):
            command('openOverview')
            wait(lambda:state()['nativeOverview'] and len(state()['overviewWindows'])==2,"Overview not ready")
            assert ctl("repl",'return hyprstack_layouts.set_mode("'+mode+'",true)')=='true'
            wait(lambda:not state()['overview'] and not state()['overviewWindows'],mode+' retained a stale overview',4)
        print('PASS: overview closes and reopens across all three window layouts')
        import signal
        def rendering():
            return json.loads(ctl('repl','return hyprstack_layouts.overview_scene("status")'))['active']
        command('openOverview')
        wait(rendering,'No native overview')
        qs.send_signal(signal.SIGSTOP)
        try:
            wait(lambda:not rendering(),'Watchdog did not reset the scene',6)
        finally:
            qs.send_signal(signal.SIGCONT)
        wait(lambda:not state()['overview'] and not state()['overviewWindows'],'Stale overview after watchdog')
        command('openOverview')
        wait(rendering,'First reopen after watchdog failed')
        escape()
        wait(lambda:not state()['overview'],'Could not dismiss recovered overview')
        print('PASS: watchdog reset, recovery and first reopen')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_OVERVIEW_TILING"):
        wait(lambda:state()["snapReady"]==2,"No clients")
        assert ctl('repl','return hyprstack_layouts.set_mode("tiling")')=='true'
        wait(lambda:not window(a)['floating'] and not window(b)['floating'],'Dwindle did not tile clients')
        c=launch(['kitty','--class','org.hics.ThirdTile','sleep','60'])
        wait(lambda:state()['snapReady']==3 and all(settled(p) for p in (a,b,c)),'Tiles not settled')
        ctl('repl','hyprstack_layouts.desktop_state(hl.get_active_monitor(), {action="add"})')
        command('openOverview')
        wait(lambda:state()['nativeOverview'] and len(state()['overviewFrames'])==3,'No tile frames')
        initial=state()
        frames=initial['overviewFrames']
        tall=max(frames,key=lambda f:f['height'])
        top,bottom=sorted((f for f in frames if f!=tall),key=lambda f:f['y'])
        assert top['x']==bottom['x'] and tall['height']>top['height'],frames
        toward=106 if tall['x']<top['x'] else 105
        away=105 if toward==106 else 106
        def press(code):
            send(keyboard,f'key {code} 1');send(keyboard,f'key {code} 0')
        def select(code,frame):
            press(code)
            wait(lambda:state()['overviewAddress']==frame['address'],lambda:(code,frame,state()['overviewAddress']),3)
            assert state()['overviewWorkspace']==initial['overviewWorkspace']
        for _ in range(3):
            previous=state()['overviewAddress']
            if previous==tall['address']:break
            press(15)
            wait(lambda:state()['overviewAddress']!=previous,'Tab did not cycle')
        assert state()['overviewAddress']==tall['address']
        select(toward,top)
        select(108,bottom)
        select(103,top)
        select(36,bottom)
        select(37,top)
        select(away,tall)
        press(109)
        wait(lambda:state()['overviewWorkspace']!=initial['overviewWorkspace'],'Page Down did not switch desktop')
        select(104,tall)
        press(28)
        wait(lambda:not state()['overview'] and json.loads(ctl('activewindow','-j')).get('address')==tall['address'],'Enter missed selected tile')
        print('PASS: tiling overview navigates native splits, switches desktops and activates the selected client')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_OVERVIEW_ROWS"):
        for i in range(5):
            launch(['kitty','--class','org.hics.Grid'+str(i),'sleep','60'])
        wait(lambda:state()["snapReady"]==7,"Missing grid clients")
        ctl('repl','hyprstack_layouts.desktop_state(hl.get_active_monitor(), {action="add"})')
        command('openOverview')
        wait(lambda:state()['nativeOverview'] and len(state()['overviewFrames'])==7,"Overview not ready")
        frames=state()['overviewFrames']
        rows={f['address']:f['gridRow'] for f in frames}
        assert max(rows.values())>=1
        origin=state()['overviewWorkspace']
        def press(code):
            send(keyboard,f'key {code} 1');send(keyboard,f'key {code} 0')
        for code,row in [(102,0),(108,1),(103,0),(36,1),(37,0)]:
            press(code)
            wait(lambda:rows.get(state()['overviewAddress'])==row,lambda:(code,state()['overviewAddress'],rows),3)
            assert state()['overviewWorkspace']==origin
        first_row=[f for f in frames if f['gridRow']==0]
        last_row=max(rows.values())
        assert len(first_row)>list(rows.values()).count(last_row),rows
        for edge in (first_row[0],first_row[-1]):
            press(102)
            wait(lambda:state()['overviewAddress']==first_row[0]['address'],'Home missed first window')
            if edge!=first_row[0]:
                for item in first_row[1:]:
                    press(106)
                    wait(lambda:state()['overviewAddress']==item['address'],'Right missed window')
            for row in range(1,last_row+1):
                press(108)
                wait(lambda:rows.get(state()['overviewAddress'])==row,'Down missed row')
            for row in reversed(range(last_row)):
                press(103)
                wait(lambda:rows.get(state()['overviewAddress'])==row,'Up missed row')
            assert state()['overviewAddress']==edge['address'],('Lost column',edge,state()['overviewAddress'],rows)
        wait(lambda:'overview-cache-hit' in (base/'shell.log').read_text(),'No window cache reuse on selection change',3)
        print('PASS: vertical overview navigation preserves both edges and reuses window records')
        press(109)
        wait(lambda:state()['overviewWorkspace']!=origin,'Page Down did not change desktops')
        escape()
        wait(lambda:not state()['overview'],'Overview did not close')
        print('PASS: native arrow and J/K row selection stay local, Page Down switches desktop')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_OVERVIEW_KEYS"):
        wait(lambda:state()["snapReady"]==2,"No clients")
        ctl('repl','hyprstack_layouts.desktop_state(hl.get_active_monitor(), {action="add"})')
        command('openOverview')
        wait(lambda:state()['nativeOverview'] and len(state()['overviewWindows'])==2,"Overview not ready")
        first,last=[w['address'] for w in state()['overviewWindows']]
        for code,address in [(107,last),(102,first),(15,last)]:
            send(keyboard,f'key {code} 1');send(keyboard,f'key {code} 0')
            wait(lambda:state()['overviewAddress']==address,lambda:(code,state()['overviewAddress'],address),3)
        origin=state()['overviewWorkspace']
        for code in (109,104):
            send(keyboard,f'key {code} 1');send(keyboard,f'key {code} 0')
            wait(lambda:(state()['overviewWorkspace']==origin)==(code==104),'Desktop navigation failed',3)
        assert state()["overviewAddress"]==last, "Returning through an empty desktop lost the selected window"
        send(keyboard,'key 109 1');send(keyboard,'key 109 0')
        wait(lambda:state()['overviewWorkspace']!=origin,'Could not revisit empty desktop')
        empty=state()['overviewWorkspace']
        assert ctl('repl',f'return hyprstack_layouts.merge_desktop(hl.get_active_monitor(),{empty},{origin})')=='true'
        command('refreshOverview')
        wait(lambda:state()['overviewWorkspace']==origin,'Removed desktop remained selected')
        assert state()['overviewAddress']==last,('Lost selection on desktop removal',last,state()['overviewAddress'])
        print('PASS: removing the empty desktop restored the previous window selection')
        escape()
        wait(lambda:not state()['overview'],'Overview failed to close')
        assert not state()['overviewWindows'] and not state()['overviewCached'], 'Closed overview retained window data'
        print('PASS: native overview End, Home, Tab, Page Down, Page Up and Escape')
        command('openOverview')
        wait(lambda:state()['nativeOverview'] and len(state()['overviewWindows'])==2,'Reopen failed')
        selected=state()['overviewAddress']
        victim=next(p for p in (a,b) if window(p)['address']==selected)
        victim.terminate()
        wait(lambda:len(state()['overviewWindows'])==1 and state()['overviewAddress'] not in ('',selected),'Lost selection on close')
        time.sleep(.55)
        frame=state()['overviewFrames'][0]
        click(frame['x']+frame['width']/2,frame['y']+frame['height']/2)
        wait(lambda:not state()['overview'],'Click did not activate surviving client')
        print('PASS: reopen, selected client exit and click on the remaining window')
        raise SystemExit(0)
    def check_private_cards(count,pid):
        wait(lambda:len((s:=state())['cards'])==count and all(c[1]==2 for c in s['cards']),lambda:state()['cards'],5)
        before=state()
        command('privateScreen')
        wait(lambda:state()['privateScreen'],'Presentation did not start')
        hidden=state()
        assert len(hidden['cards'])==count and hidden[pid]==before[pid]
        assert hidden['genericIcons']==count,'Presentation exposed application icons'
        for i,(label,capture) in enumerate(hidden['cards'],1):
            assert not capture and label in (f'Окно {i}',f'Window {i}'),(label,capture)
        command('publicScreen')
        wait(lambda:state()['cards']==before['cards'],'Card titles or previews not restored',4)
        assert state()[pid]==before[pid]
        print('PASS: private labels, released captures and preserved selection',flush=True)
    if os.environ.get("HICS_TEST_SWITCH_GRID"):
        grid_clients=[a,b]+[launch(["kitty","--class","org.hics.Grid"+str(i),"sleep","60"]) for i in range(4)]
        wait(lambda:state()["snapReady"]==6 and settled(grid_clients[-1]),'Missing grid clients')
        send(keyboard,'key 56 1')
        ctl('repl','hyprstack_layouts.window_cycle(1)')
        wait(lambda:state()['switching'],'Alt+Tab was not opened')
        for key,index in ((102,0),(108,4),(103,0),(107,5),(103,1),(106,2),(106,3),(109,5),(104,3),(108,5),(103,3),(108,5),(107,5),(103,1),(102,0)):
            send(keyboard,f'key {key} 1')
            send(keyboard,f'key {key} 0')
            wait(lambda:state()['switchIndex']==index,lambda:(key,index,state()['switchIndex']),3)
        for key,index in ((106,1),(106,2),(106,3),(108,5)):
            send(keyboard,f'key {key} 1');send(keyboard,f'key {key} 0')
            wait(lambda:state()['switchIndex']==index,'Could not reach short row')
        def creations():return (base/'shell.log').read_text().count('switch-card-created')
        wait(lambda:creations()>=6,'Missing switcher cards')
        before=creations()
        check_private_cards(6,'switchPid')
        victim=state()['switchPid']
        client=next(proc for proc in grid_clients if proc.pid==victim)
        client.terminate()
        wait(lambda:state()['switchCount']==5,'Closed client remained in Alt+Tab')
        assert state()['switchIndex']==4 and state()['switchPid']!=victim
        send(keyboard,'key 103 1');send(keyboard,'key 103 0')
        wait(lambda:state()['switchIndex']==3,lambda:(state()['switchIndex'],before,creations()),3)
        assert creations()==before,(before,creations())
        send(keyboard,'key 1 1');send(keyboard,'key 1 0');send(keyboard,'key 56 0')
        wait(lambda:not state()['switching'],'Switcher remained open after Escape')
        print('PASS: six-window Alt+Tab row navigation, Home, End and Escape')
        raise SystemExit(0)
    if os.environ.get("HICS_TEST_SNAP_ASSIST"):
        def snap(source,zone,assist=True):
            w=window(source)
            reply=ctl("repl","return hyprstack_layouts.snap("+",".join(json.dumps(v) for v in (w["address"],w["stableId"],zone,"WAYLAND-1"))+")")
            assert reply=="true",reply
            if assist: wait(lambda:'snap-assist' in ctl('layers'),'No picker')
        wait(lambda:state()["snapReady"]==2,"No shell clients")
        if os.environ.get("HICS_TEST_SNAP_CANCEL"):
            def open_offer():
                snap(a,"left")
                wait(lambda:state().get('snapPid')==b.pid,'Missing candidate')
                return int(ipc('snapSerial'))
            def closed():
                wait(lambda:ipc('snapSerial')=='0' and 'snap-assist' not in ctl('layers'),'Picker still owns input',3)
            def replay(serial):
                reply=ctl('repl',f'return hyprstack_layouts.choose_snap({serial},"{window(b)["stableId"]}")')
                assert reply=='false',('Stale selection moved a window',serial,reply)
            first=open_offer()
            escape()
            closed()
            replay(first)
            second=open_offer()
            ctl('eval','hyprstack_layouts.configure({stackSnapAssist=false})')
            closed()
            replay(second)
            ctl('eval','hyprstack_layouts.configure({stackSnapAssist=true})')
            third=open_offer()
            snap(a,'full',False)
            closed()
            replay(third)
            fourth=open_offer()
            ctl('eval',f'hyprstack_layouts.dismiss_snap({third})')
            assert int(ipc('snapSerial'))==fourth
            w=window(a)
            ctl('eval','hyprstack_layouts.action('+','.join(json.dumps(v) for v in ('drag-restore',w['address'],w['stableId']))+')')
            closed()
            replay(fourth)
            print('PASS: Escape, disable, full snap and detaching release the offer and reject delayed selection')
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_MIXED"):
            c=launch(['kitty','--class','org.hics.Mixed','sleep','90'])
            wait(lambda:state()['snapReady']==3 and settled(c),'Missing third client')
            def reset(p):
                w=window(p)
                ctl('eval','hyprstack_layouts.action('+','.join(json.dumps(v) for v in ('drag-restore',w['address'],w['stableId']))+')')
            for half,corner,last in (
                    ('left','top-right','bottom-right'), ('right','bottom-left','top-left'),
                    ('top','bottom-right','bottom-left'), ('bottom','top-left','top-right')):
                snap(b,corner)
                escape()
                wait(lambda:'snap-assist' not in ctl('layers'),'Corner popup remained open')
                snap(a,half,False)
                wait(lambda:'snap-assist' in ctl('layers') and state().get('snapPid')==c.pid,lambda:('No free quarter offered',half,corner,state().get('snapPanel')),3)
                left,top,right,bottom=json.loads(ctl('monitors','-j'))[0]['reserved']
                midx=left+(1280-left-right+1)//2
                midy=top+(900-top-bottom+1)//2
                x1,x2=(midx,1280-right) if last.endswith('right') else (left,midx)
                y1,y2=(midy,900-bottom) if last.startswith('bottom') else (top,midy)
                x,y,width,height=state()['snapPanel']
                assert abs(2*x+width-x1-x2)<2 and abs(2*y+height-y1-y2)<2,(last,x,y,width,height)
                fixed=window(b)['at']+window(b)['size']
                send(keyboard,'key 28 1');send(keyboard,'key 28 0')
                wait(lambda:'snap-assist' not in ctl('layers') and window(c)['at'][0]==x1 and
                     window(c)['size'][0]==x2-x1 and window(c)['at'][1]+window(c)['size'][1]==y2,
                     'Did not fill '+last,3)
                assert window(b)['at']+window(b)['size']==fixed
                for p in (a,b,c):reset(p)
                wait(lambda:all(settled(p) for p in (a,b,c)),'Restored windows did not settle')
                print('PASS: '+half+' and '+corner+' leave '+last+' available',flush=True)
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_SWAP"):
            def act(proc,op):
                w=window(proc)
                ctl('eval','hyprstack_layouts.action('+','.join(json.dumps(v) for v in (op,w['address'],w['stableId']))+')')
            def swap():
                command('openOverview')
                wait(lambda:state()['nativeOverview'] and len(state()['overviewFrames'])==2,'No swap candidates')
                wait(lambda:json.loads(ctl('repl','return hyprstack_layouts.overview_scene("status")'))['progress']>.99,'Scene not ready')
                scene=state()
                frames=scene['overviewFrames']
                width,height=scene['overviewSize']
                def center(f):return (f['x']+f['width']/2)*1280/width,(f['y']+f['height']/2)*900/height
                start,end=map(center,frames)
                move(*start);send(pointer,'button 272 1')
                move((start[0]+end[0])/2,(start[1]+end[1])/2);move(*end);send(pointer,'button 272 0')
                wait(lambda:state()['overviewFrames'][0]['address']==frames[1]['address'],'Drop did not swap the two cards')
                escape()
                wait(lambda:not state()['overview'] and settled(a) and settled(b),'Overview did not close')
            wait(lambda:settled(a) and settled(b),'Original windows not ready')
            normal={p:window(p)['at']+window(p)['size'] for p in (a,b)}
            snap(a,'left')
            send(keyboard,'key 28 1');send(keyboard,'key 28 0')
            wait(lambda:window(b)['at'][0]==640 and settled(a) and settled(b),'Two halves not ready')
            swap()
            assert window(b)['at'][0]==0 and window(a)['at'][0]==640
            resize_nested_compositor(compositor.pid,1100,800)
            wait(lambda:window(b)['at'][0]==0 and window(a)['at'][0]==550 and window(a)['size'][0]==550,
                 'Resize reverted the overview swap',3)
            act(b,'maximize-set')
            wait(lambda:window(b)['fullscreenClient']==1 and settled(b),'Maximize failed')
            swap()
            wait(lambda:window(a)['fullscreenClient']==1 and window(b)['fullscreenClient']==0
                 and window(b)['at'][0]==550 and window(b)['size'][0]==550,'Swap left stale maximize flags',3)
            act(a,'maximize-unset');act(b,'drag-restore')
            wait(lambda:all(window(p)['at']+window(p)['size']==normal[p] for p in (a,b)),
                 'Swap lost a personal restore rectangle')
            print('PASS: pointer swap transfers snapped and maximized slots but preserves each normal rectangle')
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_RESIZE"):
            snap(a,'left')
            wait(lambda:state()['snapGrid'][0]==1,'Missing picker')
            resize_nested_compositor(compositor.pid,960,720)
            wait(lambda:window(a)['size'][0]==480 and settled(a),'Left snap did not shrink')
            def aligned(start):
                left,top,right,bottom=json.loads(ctl('monitors','-j'))[0]['reserved']
                x,y,width,height=state()['snapPanel']
                gap=x-start
                return (left+(960-left-right+1)//2==start and 0<gap<30
                        and abs(y-top-gap)<=1 and abs(x+width+gap+right-960)<=1
                        and abs(y+height+gap+bottom-720)<=1)
            wait(lambda:aligned(480),lambda:('Picker escaped resized output',state()['snapPanel']),4)
            dock=base/'dock.qml'
            dock.write_text('''import Quickshell
import Quickshell.Wayland
PanelWindow {
    anchors.left: true
    implicitWidth: 85
    implicitHeight: 180
    exclusiveZone: 85
    color: "#364064"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
}''')
            processes.append(subprocess.Popen([QS,'-p',str(dock)],env=qsenv))
            wait(lambda:aligned(523) and window(a)['at'][0]==85 and settled(a),
                 lambda:('Picker ignored late dock',state()['snapPanel']),4)
            subprocess.run(['grim',str(base/'snap-resized.png')],env=env,check=True)
            send(keyboard,'key 28 1');send(keyboard,'key 28 0')
            wait(lambda:window(b)['at'][0]==523 and window(b)['size'][0]==437,'Selection missed the resized slot')
            print("PASS: snap picker and chosen window follow the resized work area")
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_MENU"):
            def action(op):
                w=window(a)
                ctl("repl","hyprstack_layouts.action("+",".join(json.dumps(v) for v in (op,w["address"],w["stableId"]))+")")
            wait(lambda:settled(a),'Initial geometry not ready')
            original=window(a)['size']
            snap(a,'left')
            escape()
            wait(lambda:'snap-assist' not in ctl('layers') and window(a)['size'][0]==640 and settled(a),'Left snap failed')
            action('center')
            wait(lambda:abs(window(a)['at'][0]-320)<3 and settled(a),'Center failed')
            snap(b,'right')
            wait(lambda:state()['snapGrid'][0]==1,'Centered window still occupies the left slot')
            escape()
            wait(lambda:'snap-assist' not in ctl('layers'),'Picker remained open')
            action('size-reset')
            wait(lambda:window(a)['size']==original and settled(a),'Pre-snap dimensions not restored')
            action('maximize')
            wait(lambda:window(a)['size'][0]==1280 and settled(a),'Maximize failed')
            def check_maximize_icon(icon):
                x,y=window(a)['at']
                click(x+100,y-16,273)
                wait(lambda:state()['menu'] and any(row['name']=='windowAction_maximize' and row['icon']==icon for row in state()['actions']),'Wrong maximize icon: '+icon,4)
                escape()
                wait(lambda:not state()['menu'],'Title menu stayed open')
            check_maximize_icon('filter_none')
            action('center')
            wait(lambda:window(a)['size']==original and settled(a),'Center did not unmaximize')
            assert abs(window(a)['at'][0]-(1280-original[0])/2)<3
            check_maximize_icon('crop_square')
            snap(a,'left',False)
            wait(lambda:window(a)['size'][0]==640 and settled(a),'Second snap failed')
            action('size-down')
            wait(lambda:window(a)['size'][0]<640 and settled(a),'Manual resize failed')
            snap(b,'right')
            wait(lambda:state()['snapGrid'][0]==1,'Resized window still occupies its slot')
            print("PASS: manual center and resize release snap slots, reset restores size and maximize icons track state")
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_SCREEN"):
            assert ctl("output","create","headless","HICS-SNAP").strip()=="ok"
            wait(lambda:len(json.loads(ctl("-j","monitors")))==2,"Second output missing")
            ctl("repl",'hl.dispatch(hl.dsp.focus({monitor="WAYLAND-1"}))')
            wait(lambda:json.loads(ctl("-j","activeworkspace"))["id"]==window(a)["workspace"]["id"],"Source monitor inactive")
            snap(a,'left')
            command('privateOther')
            wait(lambda:state()['privateOther'],'Second screen presentation not active')
            wait(lambda:len((s:=state())['cards'])==1 and s['cards'][0]==['Context B',2],'Private mode leaked to the first display',4)
            ctl("output","remove","HICS-SNAP")
            wait(lambda:len(json.loads(ctl("-j","monitors")))==1,"Output removal failed")
            send(keyboard,'key 28 1');send(keyboard,'key 28 0')
            wait(lambda:window(b)['at'][0]==640,"Removing another monitor broke snap selection")
            print("PASS: snap selection survives removal of an unrelated output")
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_CLOSE"):
            candidates=[b]+[launch(['kitty','--class','org.hics.SnapClose'+str(i),'sleep','90']) for i in range(3)]
            wait(lambda:state()['snapReady']==5,'Missing clients')
            snap(a,'left')
            wait(lambda:state()['snapGrid'][:2]==[4,2],'Missing snap rows')
            def key(code):
                send(keyboard,f'key {code} 1')
                send(keyboard,f'key {code} 0')
            key(102)
            key(15)
            wait(lambda:state()['snapIndex']==1,'Missing second column')
            target=state()['snapPid']
            key(108)
            wait(lambda:state()['snapIndex']==3,'Missing last candidate')
            victim=state()['snapPid']
            def creations():return (base/'shell.log').read_text().count('snap-card-created')
            wait(lambda:creations()>=4,'Missing cards')
            before=creations()
            check_private_cards(4,"snapPid")
            next(p for p in candidates if p.pid==victim).terminate()
            wait(lambda:state()['snapGrid'][0]==3 and state()['snapIndex']==2,'Stale selection')
            key(104)
            wait(lambda:state()['snapPid']==target,'Page Up lost the preferred column after close',3)
            key(109)
            wait(lambda:state()['snapIndex']==2,'Page Down missed the short row',3)
            key(103)
            wait(lambda:state()['snapPid']==target,lambda:(state()['snapIndex'],before,creations()),3)
            assert creations()==before,(before,creations())
            key(28)
            chosen=next(p for p in candidates if p.pid==target)
            wait(lambda:window(chosen)['at'][0]==640 and 'snap-assist' not in ctl('layers'),'Wrong snap target')
            print('PASS: snap card reuse, column recovery and Enter after client exit')
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_MOVE"):
            origin=window(a)["workspace"]["id"]
            c=launch(['kitty','--class','org.hics.SnapMove','sleep','60'])
            launch(['kitty','--class','org.hics.SnapFourth','sleep','60'])
            wait(lambda:state()["snapReady"]==4,"Missing snap clients")
            snap(a,'left')
            wait(lambda:state()["snapGrid"][:2]==[3,2],"Missing two-column snap grid")
            for key,index in ((102,0),(15,1),(108,2),(103,1)):
                send(keyboard,f'key {key} 1')
                send(keyboard,f'key {key} 0')
                wait(lambda:state().get('snapIndex')==index,lambda:(key,index,state().get('snapIndex')),3)
            print("PASS: snap grid restores the column across a partial row")
            ref=json.dumps("address:"+window(c)["address"])
            ctl("repl",'hl.dispatch(hl.dsp.window.move({window=hl.get_window('+ref+'),workspace="2",follow=false}))')
            wait(lambda:state()["snapGrid"][0]==2,"Stale moved candidate")
            assert 'snap-assist' in ctl('layers')
            for key,index in ((102,0),(109,1),(104,0)):
                send(keyboard,f'key {key} 1')
                send(keyboard,f'key {key} 0')
                wait(lambda:state()['snapIndex']==index,lambda:('Single-row paging',key,index,state()['snapIndex']),3)
            print("PASS: snap grid page keys reach both ends after shrinking to a single row")
            ref=json.dumps("address:"+window(a)["address"])
            ctl("repl",'hl.dispatch(hl.dsp.window.move({window=hl.get_window('+ref+'),workspace="2",follow=false}))')
            wait(lambda:window(a)["workspace"]["id"]==2,"Source did not move")
            wait(lambda:'snap-assist' not in ctl('layers'),'Stale picker captured the keyboard after a silent source move',3)
            assert json.loads(ctl("-j","activeworkspace"))["id"]==origin
            print('PASS: silent snap source move releases picker')
            raise SystemExit(0)
        if os.environ.get("HICS_TEST_SNAP_SPECIAL"):
            assert all(window(p)["workspace"]["name"]=="special:music" for p in (a,b))
        original=window(b)['size']
        x,y=window(a)['at']
        move(x+130,y-14)
        send(pointer,'button 272 1')
        for dx in (12,40,80):
            move(x+130-dx,y-14+dx)
        move(2,450)
        send(pointer,'button 272 0')
        wait(lambda:'snap-assist' in ctl('layers'),'No picker after edge drag')
        # The whole body of Context B should be blue, including the upper
        # left of the thumbnail during an overlapping focus handoff.
        from PIL import Image
        def captured():
            path=base/'snap.png'
            subprocess.run(['grim',str(path)],env=env,check=True)
            with Image.open(path) as image:
                return all(b>120 and r<85 and g<110
                           for r,g,b in (image.getpixel((x,y))[:3] for x in (770,1120) for y in (385,590)))
        wait(captured,'Missing or displaced snap thumbnail',4)
        # Recheck once the short live-capture handoff has ended.
        time.sleep(.65)
        wait(captured,'Thumbnail became invalid after the focus handoff',3)
        send(keyboard,'key 28 1');send(keyboard,'key 28 0')
        time.sleep(.5)
        assert window(b)['at'][0]==640
        x,y=window(b)['at']
        move(x+160,y-14)
        send(pointer,'button 272 1')
        for delta in (12,40,120,240):
            move(x+160-delta,y-14+delta)
            time.sleep(.04)
        send(pointer,'button 272 0')
        time.sleep(.5)
        assert window(b)['size']==original,(window(b)['size'],original)
        snap(a,'top-left')
        escape()
        wait(lambda:'snap-assist' not in ctl('layers'),'Escape did not dismiss picker')
        assert window(b)['size']==original
        ctl("repl","hyprstack_layouts.configure({stackSnapAssist=false})")
        snap(a,'left',False)
        wait(lambda:window(a)['size'][1]>450,'Edge snap disabled with suggestions')
        assert not json.loads((base/'config/hics/layouts.json').read_text())['stackSnapAssist']
        assert 'snap-assist' not in ctl('layers')
        ctl("repl","hyprstack_layouts.configure({stackSnapAssist=true})")
        snap(a,'top-left')
        time.sleep(.3)
        click(945,220)
        wait(lambda:window(b)['at'][0]==640 and window(b)['size'][1]<450,'Quarter not filled')
        print('PASS: snap assist, keyboard, restore, Escape, corner click')
        c,d=[launch(['kitty','--class','org.hics.'+name,'--title',name,'sleep','60']) for name in ('Third','Fourth')]
        wait(lambda:state()["snapReady"]==4,'Missing extra clients')
        snap(a,'top-left')
        wait(lambda:state()["snapGrid"] and state()["snapGrid"][0]>=2,"Missing snap candidates")
        count,columns,height,cell=state()["snapGrid"]
        page=columns*min((count-1)//columns,max(1,int(height/cell)))
        for key,index in ((102,0),(109,page),(104,0),(107,count-1),(109,count-1),(102,0)):
            send(keyboard,f'key {key} 1')
            send(keyboard,f'key {key} 0')
            wait(lambda:state().get('snapIndex')==index,lambda:(key,index,state().get('snapIndex')),3)
        for count in (3,4):
            time.sleep(.35)
            send(keyboard,'key 28 1');send(keyboard,'key 28 0')
            wait(lambda:sum(w['size'][0]==640 for w in clients())==count,'Quarter not filled')
        wait(lambda:'snap-assist' not in ctl('layers'),'Picker still visible')
        assert len({tuple(w['at']) for w in clients()})==4
        print('PASS: four quarters')
        raise SystemExit(0)
    assert not state()['connected']
    command('feedback');wait(lambda:state()['connected'],'No private feedback connection')
    send(keyboard,'key 42 1');send(keyboard,'key 42 0')
    click(25,350)
    wait(lambda:state()['keys']==1 and state()['buttonsReceived']==1,'Missing or duplicate release sound')
    command('private');wait(lambda:not state()['connected'],'Private input did not stop pulses')
    send(keyboard,'key 42 1');send(keyboard,'key 42 0')
    assert state()['keys']==1
    command('private');wait(lambda:state()['connected'],'Sound connection did not recover')
    command('feedback');wait(lambda:not (Path(env['XDG_RUNTIME_DIR'])/'hypr'/instance['instance']/'hics-tick').exists(),'Feedback socket still active')
    send(keyboard,'key 42 1');send(keyboard,'key 42 0')
    assert state()['keys']==1
    print('PASS: opt-in key and button release pulses and disconnect',flush=True)
    command('launcher');s=wait(lambda:(s:=state()) and s['listOpen'] and s['list']['h']>100 and s,'Panel did not open dock list');width=s['list']['w']
    assert not s['normalLauncher'],'Duplicate launcher is visible'
    wait(lambda:state().get('resultActions') and state()['resultActions']['visible'],'No launcher actions')
    time.sleep(.5)
    button=state()['resultActions']
    click(button['x']+button['w']/2,button['y']+button['h']/2)
    wait(lambda:state().get('choosing'),'Result actions did not open')
    escape();wait(lambda:not state().get('choosing') and state()['launcher'],'Escape did not return to results')
    command("tileLayout")
    wait(lambda:state().get("columns",0)>1 and state().get("appIndex")==0,"Launcher tiles did not load")
    for key,index in [(106,1),(105,0)]:
        send(keyboard,f"key {key} 1");send(keyboard,f"key {key} 0")
        wait(lambda:state().get("appIndex")==index,"Horizontal tile navigation failed")
    command("minimalLayout")
    escape();wait(lambda:not state()['launcher'],'Launcher Escape failed')
    command('grid');wait(lambda:state()['listOpen'],'Dock grid did not open');assert abs(state()['list']['w']-width)<2
    click(20,200);wait(lambda:not state()['listOpen'],'Outside list click failed')
    print('PASS: panel/dock launcher share width, origin, Escape and outside dismissal',flush=True)
    command('sidebar')
    wait(lambda:state().get('notices')==3,'Notification groups did not load')
    time.sleep(.6)
    command('filter')
    wait(lambda:state().get('notices')==1 and not state().get('clear'),'Notification filter or clear scope failed')
    escape();wait(lambda:state().get('notices')==3 and state()['sidebar'],'Escape did not clear notification filter')
    escape();wait(lambda:not state()['sidebar'],'Notification center did not close')
    print('PASS: filtered notification body, clear scope and nested Escape',flush=True)
    command('dashboard')
    wait(lambda:state()['dashboard'] and state().get('resourcesTab'),'Dashboard did not open')
    time.sleep(.6)
    wait(lambda:state()['aligned'],'Calendar dates do not line up with weekday headers')
    print('PASS: all 42 calendar cells align with their weekday headings',flush=True)
    tab=state()['resourcesTab']
    click(tab['x']+tab['w']/2,tab['y']+tab['h']/2)
    wait(lambda:state()['tab']==2 and state()['dashboard'],'Dashboard tab did not switch')
    escape();wait(lambda:not state()['dashboard'],'Dashboard Escape failed')
    command('session');wait(lambda:state()['session'],'Session did not open');click(30,300);wait(lambda:not state()['session'],'Session outside click failed')
    def logout_ready():
        return any(layer['namespace']=='hics-logout-confirmation' for monitor in json.loads(ctl('-j','layers')).values() for layers in monitor['levels'].values() for layer in layers)
    # Move from the previous session click so the new surface receives pointer enter.
    command('logout');wait(logout_ready,'Logout did not map');click(120,410);wait(lambda:not state()['logout'],'Logout outside click failed')
    command('logout');wait(logout_ready,'Logout did not remap');escape();wait(lambda:not state()['logout'],'Logout Escape failed')
    print('PASS: dashboard Escape; overlay session/logout cancel on outside click and Escape',flush=True)
    command('session');wait(lambda:state()['suspend'],'Sleep button not created');time.sleep(.6)
    s=state()['suspend'];assert s['visible'] and s['y']>=0 and s['y']+s['h']<=900,s
    subprocess.run(['grim',str(base/'power-menu.png')],env=env,check=True,capture_output=True)
    click(s['x']+s['w']/2,s['y']+s['h']/2)
    wait(lambda:(base/'logind.trace').exists() and 'Suspend True' in (base/'logind.trace').read_text(),'Sleep button did not call private logind Suspend')
    wait(lambda:not state()['session'],'Sleep did not dismiss power menu')
    time.sleep(.6);command('session');wait(lambda:state()['suspend'],'Sleep button did not reopen');time.sleep(.6)
    for key in (108,28):send(keyboard,f'key {key} 1');send(keyboard,f'key {key} 0')
    wait(lambda:(base/'logind.trace').read_text().count('Suspend True')==2,lambda:'Keyboard navigation did not reach sleep: '+str(state()))
    wait(lambda:not state()['session'],'Keyboard sleep did not dismiss menu')
    print('PASS: sleep button calls fake logind Suspend and dismisses menu without sleeping host',flush=True)

    icon=state()['audioIcon']
    assert icon,'No audio status icon'
    move(icon['x']+icon['w']/2,icon['y']+icon['h']/2)
    wait(lambda:state()['popout']['h']>20,'Audio hover did not open popout')
    command('audio')
    def audio_surfaces():
        s=state()
        o,p=s['osd'],s['popout']
        return (o,p) if o['w']>40 and o['h']>10 and p['h']>20 else None
    o,p=wait(audio_surfaces,'Audio OSD did not open next to popout',3)
    assert not(o['x']<p['x']+p['w'] and p['x']<o['x']+o['w'] and o['y']<p['y']+p['h'] and p['y']<o['y']+o['h']),(o,p)
    subprocess.run(['grim',str(base/'audio.png')],env=env,check=True,capture_output=True)
    command('close');print('PASS: audio popout and external OSD remain separate adjacent surfaces',flush=True)
    command('staleTitle')
    assert not state()['menu'], 'Stale titlebar request captured keyboard or pointer'
    def menu():
        command('close');wait(lambda:settled(a),'Geometry did not settle');w=window(a);click(w['at'][0]+100,w['at'][1]-16,273);return wait(lambda:(s:=state()) and s['menu'] and s,'Native right click did not open menu')
    time.sleep(.55)
    move(550,420)
    time.sleep(.35)
    for panel in ('layouts','bluetooth','operations','kblayout','lockstatus','network'):
        command('popout/'+panel)
        time.sleep(.6)
        s=state()
        assert s['currentPanel']==panel and s['popout']['h']>10,(panel,s['currentPanel'],s['popout'])
        subprocess.run(['grim',str(base/(panel+'.png'))],env=env,check=True)
    command('testNetwork')
    time.sleep(.65)
    assert state()['selectedNetwork']=='<Test network>','Network lost when the list unloaded'
    subprocess.run(['grim',str(base/'wireless.png')],env=env,check=True)
    command('close')
    print('PASS: panel switching and retained network selection without credentials',flush=True)
    command('brightness')
    time.sleep(.32)
    subprocess.run(['grim',str(base/'brightness.png')],env=env,check=True)
    command('close')
    command('clipboard')
    wait(lambda:state()['clipboard'] and state()['historyCount']==3,'Private clipboard did not load')
    time.sleep(.65)
    subprocess.run(['grim',str(base/'clipboard.png')],env=env,check=True)
    button=state()['clearHistory']
    click(button['x']+button['w']/2,button['y']+button['h']/2)
    wait(lambda:not state()['clearHistory']['visible'],'Clear action skipped confirmation')
    subprocess.run(['grim',str(base/'clear.png')],env=env,check=True)
    escape()
    wait(lambda:state()['clipboard'] and state()['clearHistory']['visible'],'Escape did not cancel clear')
    assert state()['historyCount']==3
    command('searchHistory')
    wait(lambda:state()['filteredCount']==1,'History filtering failed')
    click(button['x']+button['w']/2,button['y']+button['h']/2)
    confirm=wait(lambda:(b:=state()['confirmClear']) and b['visible'] and b,'Missing clear confirmation')
    click(confirm['x']+confirm['w']/2,confirm['y']+confirm['h']/2)
    wait(lambda:state()['historyCount']==1,'Clear did not preserve the pinned entry')
    assert json.loads((history/'index.json').read_text())['entries'][0]['pinned']
    escape()
    wait(lambda:not state()['clipboard'],'Clipboard failed to close')
    print('PASS: clipboard cancellation, filtering and clearing preserve pinned entries',flush=True)
    command('switch')
    wait(lambda:state()['switching'],'Switcher did not open')
    selected=state()['switchIndex']
    command('switch')
    wait(lambda:state()['switchIndex']!=selected,'Switcher did not advance')
    time.sleep(.45)
    from PIL import Image
    def switch_previews():
        path = base/'switcher.png'
        subprocess.run(['grim',str(path)],env=env,check=True)
        with Image.open(path) as image:
            colors = [image.getpixel((image.width//2 + dx, image.height//2 + 30))[:3]
                      for dx in (-116, 116)]
            return (any(r > 120 and g < 95 and b < 95 for r,g,b in colors)
                    and any(b > 120 and r < 85 and g < 110 for r,g,b in colors))
    wait(switch_previews, 'Alt+Tab did not capture both external windows', 3)
    command('cancelSwitch')
    wait(lambda:not state()['switching'],'Switcher did not dismiss')
    s=menu();time.sleep(.4);subprocess.run(['grim',str(base/'window-menu.png')],env=env,check=True,capture_output=True)
    for code,actionName in [(108,'minimize'),(107,'close'),(102,'keep-above'),(103,'close')]:
        send(keyboard,f'key {code} 1')
        send(keyboard,f'key {code} 0')
        wait(lambda:state()['focusedAction']=='windowAction_'+actionName,'Menu keyboard focus failed at '+actionName)
    escape();wait(lambda:not state()['menu'],'Window menu Escape failed')
    menu();click(20,600);wait(lambda:not state()['menu'],'Window menu outside click failed')
    print('PASS: native titlebar context menu opens above windows and dismisses',flush=True)
    def action(operation):
        s=menu();entry=next(row for row in s['actions'] if row['name']=='windowAction_'+operation);box=entry['box']
        click(box['x']+box['w']/2,box['y']+box['h']/2)
        wait(lambda:not state()['menu'],'Menu action did not dismiss')
    def focus(process):ctl('repl','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+window(process)['address'])+')}))')
    def active():return json.loads(ctl('-j','activewindow')).get('pid')
    original=window(a)['size'];action('size-up');wait(lambda:window(a)['size'][0]>original[0]+20,'Window size did not increase')
    action('size-reset');wait(lambda:abs(window(a)['size'][0]-original[0])<3,'Window size did not restore')
    action('center');wait(lambda:abs(window(a)['at'][0]-(1280-window(a)['size'][0])/2)<3,'Center did not apply')
    action('maximize');wait(lambda:window(a)['size'][0]>=1270,'Maximize did not apply')
    action('maximize');wait(lambda:window(a)['size'][0]<1270,'Restore did not apply')
    action('keep-above');focus(b)
    wb=window(b);click(wb['at'][0]+30,wb['at'][1]-16)
    wait(lambda:active()==b.pid,'Background window titlebar click did not focus it')
    wa,wb=window(a),window(b);px=max(wa['at'][0],wb['at'][0])+30;py=max(wa['at'][1],wb['at'][1])+30
    click(px,py);wait(lambda:active()==a.pid,'Keep above did not preserve input Z order')
    action('keep-above')
    action('fullscreen');wait(lambda:window(a)['fullscreen']==2,'Fullscreen did not apply')
    ctl('repl','hyprstack_layouts.action("fullscreen",'+json.dumps(window(a)['address'])+','+json.dumps(window(a)['stableId'])+')')
    wait(lambda:window(a)['fullscreen']==0,'Fullscreen did not restore')
    action('minimize');wait(lambda:window(a)['workspace']['name'].startswith('special:'),'Minimize did not apply')
    ctl('repl','hyprstack_layouts.action("restore",'+json.dumps(window(a)['address'])+','+json.dumps(window(a)['stableId'])+')')
    wait(lambda:not window(a)['workspace']['name'].startswith('special:'),'Restore did not apply')
    print('PASS: context actions resize/reset, center, maximize/restore, keep above, fullscreen and minimize',flush=True)
    # A real Qt data-device file drag, not a synthetic DropArea signal.
    file=base/'example.txt';file.write_text('Only a private fixture')
    source=launch(['python3',str(ROOT/'tests/fixtures/canvas-qt-input-app.py')],{'QT_QPA_PLATFORM':'wayland','HICS_TEST_FILE_DRAG':str(file)})
    w=window(source)
    ctl('repl','local w=hl.get_window('+json.dumps('address:'+w['address'])+');hl.dispatch(hl.dsp.window.resize({window=w,x=400,y=240,relative=false}));hl.dispatch(hl.dsp.window.move({window=w,x=750,y=160,relative=false}))')
    wait(lambda:settled(source) and len(state()['buttons'])>=3,'Drag source did not settle')
    w=window(source);sx,sy=w['at'][0]+80,w['at'][1]+100
    target=next(b for b in state()['buttons'] if b['key']=='org.hics.Context')['box'];tx,ty=target['x']+target['w']/2,target['y']+target['h']/2
    def drag_to_dock():
        # Isolate dock dwell from window dwell by approaching along the edge.
        focus(source);move(sx,sy);send(pointer,'button 272 1')
        x,y=sx,sy
        for dx,dy in ((1190,sy),(1190,810),(tx,810),(tx,ty)):
            for step in range(1,6):
                move(x+(dx-x)*step/5,y+(dy-y)*step/5);time.sleep(.02)
            x,y=dx,dy
    drag_to_dock()
    assert active()!=a.pid,'File drag activated without its hover delay'
    wait(lambda:state()['draggingFiles'] and state()['fileDragTarget']=='org.hics.Context',lambda:'Real file drag did not enter dock: '+json.dumps(state()),4)
    for step in range(16):
        move(tx+(6 if step%2 else -6),ty)
        time.sleep(.09)
        assert active()!=a.pid,"Motion within a single dock slot activated the window"
    move(tx,ty)
    time.sleep(.72)
    assert active()!=a.pid,"Activation delay did not restart on motion"
    wait(lambda:active()==a.pid,lambda:'Hovering a dragged file did not reveal the application: '+json.dumps(state()),4)
    send(pointer,'button 272 0')
    wait(lambda:not state()['draggingFiles'],'File drag did not finish')
    wait(lambda:all(b['pulse']==0 for b in state()['buttons']),'Drag highlight stuck after release',2)
    drag_to_dock()
    wait(lambda:state()['fileDragTarget']=='org.hics.Context','Second file drag did not enter dock')
    dest=window(a)
    def capture_drag(name):
        from PIL import Image
        path=base/(name+'.png')
        subprocess.run(['grim',str(path)],env=env,check=True)
        with Image.open(path) as frame:
            return frame.getpixel((dest['at'][0]+1,dest['at'][1]+100))
    before=capture_drag('drag-before')
    for step in range(15):
        move(dest["at"][0]+35+step*4,dest["at"][1]+80)
        time.sleep(.08)
        assert active()!=a.pid,"Crossing the drop surface stole keyboard focus"
    assert capture_drag('drag-hover')!=before,'Missing drop outline during motion'
    move(100,720);send(pointer,'button 272 0');time.sleep(1.2)
    assert capture_drag('drag-clear')==before,'Drop outline remained after exit'
    assert active()!=a.pid,'Leaving dock did not cancel pending file activation'
    drag_to_dock()
    wait(lambda:state()['fileDragTarget']=='org.hics.Context','Third file drag did not enter dock')
    move(dest['at'][0]+65,dest['at'][1]+80)
    time.sleep(.65)
    assert active()!=a.pid,'Window activated too soon'
    wait(lambda:active()==a.pid,'Stationary drag did not raise the window',3)
    send(pointer,'button 272 0')
    source.terminate();source.wait(timeout=5)
    print('PASS: real file drag reveals the running application after its delay',flush=True)
    action('overview');wait(lambda:state()['overview'] and state()['nativeOverview'],'Show all windows did not open native overview')
    time.sleep(.65)
    subprocess.run(['grim',str(base/'overview.png')],env=env,check=True)
    escape();wait(lambda:not state()['overview'],'Overview Escape failed')
    print('PASS: context menu opens native overview; leaving a file drag cancels activation',flush=True)
    action('keep-above');action('close');wait(lambda:not window(a),'Context close did not close selected window');assert window(b),'Context close affected another application'
    move(400,310)
    command("enableCorner")
    move(1278,2 if state()["bottomBar"] else 898)
    wait(lambda:state().get("quick") and state()["quick"]["visible"],"Quick actions missing")
    time.sleep(.5)
    assert not state()["withVitals"]
    escape()
    wait(lambda:not state()["session"],"Quick panel did not dismiss at the corner")
    time.sleep(.5)
    assert not state()["session"], "Stationary pointer reopened the panel"
    move(400,310)
    move(1278,2 if state()["bottomBar"] else 898)
    wait(lambda:state()["session"] and state().get("quick"),"Corner did not rearm")
    time.sleep(.5)
    tile=state()["quick"]
    click(tile["x"]+tile["w"]/2,tile["y"]+tile["h"]/2,273)
    wait(lambda:state().get("detail")=="keepAwake","Right click did not open quick actions")
    escape()
    wait(lambda:state().get("detail")=="","Escape did not return to tiles")
    wait(lambda:state()["quick"]["visible"],"Tile grid did not return")
    escape()
    wait(lambda:not state()["session"],"Quick actions did not dismiss")
    time.sleep(.5)
    power=state()["powerIcon"]
    assert power, "Missing power icon"
    click(power["x"]+power["w"]/2,power["y"]+power["h"]/2,274)
    wait(lambda:state()["session"] and state()["withVitals"],"Middle click did not show system load")
    time.sleep(.5)
    snapshot=state()
    panel,dock=snapshot["centerBox"],snapshot["dockBox"]
    if dock["visible"]:
        assert (panel["x"]+panel["w"]<=dock["x"] or dock["x"]+dock["w"]<=panel["x"]
                or panel["y"]+panel["h"]<=dock["y"] or dock["y"]+dock["h"]<=panel["y"]), (panel,dock)
    button=snapshot["centerPower"]
    click(button["x"]+button["w"]/2,button["y"]+button["h"]/2)
    wait(lambda:state()["powerAction"] and state()["powerAction"]["visible"],"Power actions did not open")
    escape()
    wait(lambda:state()["session"] and not state()["powerAction"],"Power actions remained loaded after Escape")
    escape()
    wait(lambda:not state()["session"],"Load panel did not dismiss")
    print("PASS: quick actions, secondary click, nested Escape, middle click and dock clearance",flush=True)
    command("utilities")
    wait(lambda:state()["recordPicker"] and state()["recordPicker"]["w"]>150,"Recorder controls did not fit")
    command("recordMenu")
    wait(lambda:state()["recordOpen"] and state()["popupFocus"],"Recorder menu did not take input")
    escape()
    wait(lambda:not state()["popupFocus"],"Recorder menu did not release input on Escape")
    command("recordMenu")
    wait(lambda:state()["popupFocus"],"Recorder menu did not reopen")
    click(30,280)
    wait(lambda:not state()["popupFocus"],"Recorder menu did not dismiss on outside click")
    command("recordMenu")
    wait(lambda:state()["recordOpen"],"Recorder options did not reopen before confirmation")
    command("confirmFixture")
    wait(lambda:state()["confirmingDelete"] and not state()["recordOpen"] and state()["popupFocus"],"Deletion dialog did not replace recorder menu")
    escape()
    wait(lambda:not state()["popupFocus"],"Deletion dialog did not cancel on Escape")
    command("confirmFixture")
    wait(lambda:state()["popupFocus"],"Deletion dialog did not reopen")
    click(30,280)
    wait(lambda:not state()["popupFocus"],"Deletion dialog did not cancel on outside click")
    command("hideUtilities")
    print("PASS: utility menu fits, accepts Escape and releases the drawer mask",flush=True)
    command("openForm")
    wait(lambda:active()==qs.pid,"No focus for menu fixture")
    def key(code):
        send(keyboard,f"key {code} 1")
        send(keyboard,f"key {code} 0")
    command("openMenu")
    wait(lambda:state()["menuFocus"] and state()["cursor"]==0,"Menu did not start at active row")
    key(108)
    wait(lambda:state()["cursor"]==1,"Menu down did not advance")
    key(28)
    wait(lambda:not state()["expanded"] and state()["selected"]==2,"Enter failed to select second row")
    command("openMenu")
    wait(lambda:state()["cursor"]==1,"Reopening lost selection")
    key(107)
    wait(lambda:state()["cursor"]==2,"End did not move to last row")
    escape()
    wait(lambda:not state()["expanded"] and state()["selected"]==2,"Escape committed an action")
    command("hideForm")
    print("PASS: split menu keyboard selection, reopen and cancellation",flush=True)
    command("authFixture")
    wait(lambda:state()["authFocused"],"Authentication field did not take focus")
    key(30)
    wait(lambda:state()["canSubmit"],"Test response was not accepted")
    key(28)
    wait(lambda:state()["authCount"]==1 and not state()["canSubmit"],"Failed response was retained")
    escape()
    wait(lambda:not state()["showAuth"],"Authentication did not cancel")
    command("trialFixture")
    wait(lambda:state()["trialFocused"],"Trial dialog did not take focus")
    escape()
    wait(lambda:state()["reverted"],"Escape did not revert trial")
    print("PASS: mock authorization failure, cancellation and display rollback",flush=True)
    assert not ctl('configerrors'),ctl('configerrors')
    errors=(base/'shell.log').read_text()
    assert not any(s in errors for s in ('TypeError:','ReferenceError:','Cannot assign to non-existent','Binding loop')),errors[-6000:]
    print('PASS: no QML construction/runtime errors',flush=True)
finally:
    for p in reversed(processes):
        if p.poll() is None:
            p.terminate()
            try:p.wait(timeout=5)
            except subprocess.TimeoutExpired:p.kill();p.wait()
    error=sys.exception()
    success=error is None or (isinstance(error,SystemExit) and error.code in (0,None))
    if success and os.environ.get("HICS_KEEP_TEST_ARTIFACTS") != "1":
        shutil.rmtree(base)
    else:
        print("Artifacts:",base,flush=True)
