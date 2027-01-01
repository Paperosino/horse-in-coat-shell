#!/usr/bin/env python3
"""Exercise production Alt+Tab with actual keyboard events in nested Hyprland."""
import json, os, shlex, shutil, signal, subprocess, tempfile, time
from pathlib import Path
from integration_support import require_wayland_session, resize_nested_compositor, snapshot_qml_runtime

require_wayland_session()
ROOT = Path(__file__).resolve().parents[1]
QS = '/usr/share/hics/qs/bin/hics-qs'
with tempfile.TemporaryDirectory(prefix='hics-alt-tab-') as name:
    base = Path(name); processes = []
    def wait(fn, label, timeout=15):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            result = fn()
            if result: return result
            time.sleep(.04)
        raise AssertionError(label() if callable(label) else label)
    try:
        shell = base/'shell'; shutil.copytree(ROOT/'shell', shell, ignore=shutil.ignore_patterns('plugin','extras','__pycache__'))
        path=shell/"modules/areapicker/AreaPicker.qml"
        path.write_text(path.read_text().replace('clipboardCopy.imagePath = path;', 'console.log("PICKER_RESULT",path);return;'))
        path=shell/"modules/areapicker/RopeFrame.qml"
        grab='if(settling && visible)root.grabToImage(image=>{image.saveToFile('+json.dumps(str(base/"rope.png"))+');console.log("ROPE_SETTLED")});settling=false;'
        path.write_text(path.read_text().replace('settling=false;',grab))
        path=shell/"services/Recorder.qml"
        path.write_text(path.read_text().replace('function start(extraArgs = []): void {','function start(extraArgs = []): void {console.log("TEST_RECORD",extraArgs);return;'))
        path=shell/"modules/launcher/Wrapper.qml"
        path.write_text(path.read_text().replace("id: root", "id: root\n    readonly property var tool: content.item?.tool ?? \"\"\n    readonly property bool searchFocused: content.item?.searchFocused ?? false",1))
        path=shell/"modules/launcher/Content.qml"
        path.write_text(path.read_text().replace("id: root", "id: root\n    readonly property var tool: list.currentList?.currentItem?.modelData?.key ?? \"\"\n    readonly property bool searchFocused: searchObject.activeFocus",1))
        path = shell/'shell.qml'; source = path.read_text().replace("Chalk { blocked:", "Chalk { id: chalk; blocked:").replace('ShortcutHelp { authenticationActive:', 'ShortcutHelp { id: hints; authenticationActive:').replace('SwitcherModule.WindowSwitcher {}', '''SwitcherModule.WindowSwitcher {}
    IpcHandler { target: "switcherTest"; function state(): string { return JSON.stringify({tasks:ShellState.componentsFor(Quickshell.screens[0]).panels.dock.motionButtons.filter(b=>b.visible && b.objectName==="dockTaskButton").map(b=>{const p=b.mapToItem(null,b.width/2,b.height/2);return {x:p.x,y:p.y,ids:b.windows.map(w=>w.lastIpcObject.address)}}),interactive:chalk.interactive,tool:ShellState.componentsFor(Quickshell.screens[0])?.panels?.launcher?.tool,ink:chalk.count,colour:chalk.colour,drawing:chalk.drawing,ready:StartupPerformance.firstFrame,focus:ShellState.componentsFor(Quickshell.screens[0])?.panels?.launcher?.searchFocused ?? false,launcherReady:ShellState.componentsFor(Quickshell.screens[0])?.panels?.launcher?.visible ?? false,help:hints.opened, hint:hints.hint, dashboard:ShellState.forActive()?.dashboard ?? false, offset: WindowSwitcher.testScroller?.contentY, moving: WindowSwitcher.testScroller?.moving, selection: WindowSwitcher.windows[WindowSwitcher.index]?.lastIpcObject?.address ?? "", launcher: ShellState.forActive()?.launcher ?? false, opened: WindowSwitcher.opened, count: WindowSwitcher.windows.length, candidates: WindowSwitcher.taskList().length, active: Hypr.activeToplevel?.lastIpcObject?.address ?? "", stacking: Hypr.stacking, index: WindowSwitcher.index}); } function accept(): void { WindowSwitcher.accept(); }
        function privacy(enabled: bool): bool {
            if (enabled) {
                Presentation.hidePrivateContent = true;
                Presentation.begin(WindowSwitcher.screen.name);
            } else Presentation.end();
            return Presentation.privateOn(WindowSwitcher.screen);
        }
        function applyProfile(name: string): string {
            ShortcutEditor.configure({profile:name});
            return ShortcutEditor.error || ShortcutEditor.settings.profile;
        }
        function resetLauncher(): string {
            ShortcutEditor.refresh();
            const action = ShortcutEditor.actions.find(a => a.description === "Shell: Open launcher");
            if (!action) return "Launcher action missing";
            ShortcutEditor.reset(action.id);
            return ShortcutEditor.error || "ok";
        } }'''); path.write_text(source)
        for p in ('home','config/hics','data/native','user-data','cache','state'): (base/p).mkdir(parents=True)
        (base/'config/hics/layouts.json').write_text('{"mode":"stacking"}')
        for lib in ('hics-bars.so','hics-window-management.so','hics-motion.so','libhics-render-dispatch.so'):
            shutil.copy2(ROOT/'build'/lib, base/'data/native'/lib)
        shutil.copy2(ROOT/'build/third_party/phantomat/libspatialoverview.so',base/'data/native/libspatialoverview.so')
        config=ROOT/'shell/assets/hyprland/config'; lua=base/'test.lua'
        lua.write_text('package.path='+json.dumps(str(config/'?.lua')+';')+'..package.path\npackage.preload["scheme.current"]=function()return require("scheme.default")end\nhl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n'+''.join('dofile('+json.dumps(str(p))+')\n' for p in (config/'hyprland/animations.lua',config/'hyprland/gestures.lua',ROOT/'shell/assets/hyprland/layouts.lua')))
        lua.write_text(lua.read_text()+'\nhl.device({name="wl_pointer",enabled=false})\n')
        settings = base/'config/hics/workspace.json'
        settings.write_text(json.dumps({'shortcuts':{'overrides':{'Shell: Open launcher\n':{'keys':['SUPER + Space'],'defaultKeys':['SUPER + SUPER_L','SUPER + D'],'modified':False}}}}))
        desktop_keys = bool(os.environ.get("HICS_TEST_DESKTOP_KEYS"))
        if desktop_keys:
            settings.write_text(json.dumps({'shortcuts':{'profile':'windows'}}))
        custom_cycle = bool(os.environ.get("HICS_TEST_SWITCHER_CUSTOM"))
        if custom_cycle:
            settings.write_text(json.dumps({'shortcuts':{'overrides':{
                'Windows: Next window\n':{'keys':['CTRL + F9','F10']},
                'Windows: Previous window\n':{'keys':['SUPER + F11','CTRL + SHIFT + F9']}
            }}}))
        lua.write_text(lua.read_text().replace('dofile(' + json.dumps(str(ROOT/'shell/assets/hyprland/layouts.lua')),
            'hics_shortcuts=dofile('+json.dumps(str(ROOT/'shell/assets/hyprland/shortcuts.lua'))+').install()\n'
            'hl.bind("SUPER + SUPER_L",hl.dsp.global("hyprstack:launcher"),{release=true,description="Shell: Open launcher"})\n'
            'dofile(' + json.dumps(str(ROOT/'shell/assets/hyprland/layouts.lua'))))
        switcher = shell/'modules/switcher/WindowSwitcher.qml'
        marker = 'captureSource: card.modelData?.wayland ?? null'
        source = switcher.read_text()
        assert source.count(marker) == 1, 'Missing Alt+Tab preview source'
        service=shell/'services/WindowSwitcher.qml'
        service.write_text(service.read_text().replace('property bool opened', 'property var testScroller\n    property bool opened'))
        source=source.replace('id: scroller', 'id: scroller\n                    Component.onCompleted: WindowSwitcher.testScroller = scroller')
        switcher.write_text(source.replace(marker, marker + '\n                                                onHasContentChanged: if (hasContent && card.minimized) console.log("minimized frame received")'))
        busconf=base/'bus.conf'; busconf.write_text('<busconfig><type>session</type><listen>unix:path='+str(base/'bus')+'</listen><auth>EXTERNAL</auth><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
        env=dict(os.environ, HOME=str(base/'home'), XDG_CONFIG_HOME=str(base/'config'), XDG_DATA_HOME=str(base/'user-data'), XDG_STATE_HOME=str(base/'state'), XDG_CACHE_HOME=str(base/'cache'), HYPRSTACK_DATA_DIR=str(base/'data'), HICS_DATA_DIR=str(base/'data'), AQ_BACKEND='wayland', HYPRSTACK_NESTED='1', HICS_NO_ONBOARDING='1', DBUS_SYSTEM_BUS_ADDRESS='unix:path='+str(base/'absent'), PIPEWIRE_REMOTE='hics-test-absent', PULSE_SERVER='unix:'+str(base/'absent-pulse'))
        env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
        bus=subprocess.Popen(['dbus-daemon','--nofork','--print-address=1','--config-file='+str(busconf)],stdout=subprocess.PIPE,text=True); processes.append(bus); env['DBUS_SESSION_BUS_ADDRESS']=bus.stdout.readline().strip()
        log=(base/'compositor.log').open('w'); compositor=subprocess.Popen(['Hyprland','--config',str(lua)],env=env,stdout=log,stderr=subprocess.STDOUT); processes.append(compositor)
        instance=wait(lambda:next((i for i in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if i['pid']==compositor.pid),None),'No nested compositor')
        resize_nested_compositor(compositor.pid); env.update(WAYLAND_DISPLAY=instance['wl_socket'], HYPRLAND_INSTANCE_SIGNATURE=instance['instance'])
        def ctl(*args): return subprocess.check_output(['hyprctl','-i',instance['instance'],*args],text=True,timeout=8).strip()
        assert not ctl('configerrors'),ctl('configerrors')
        keys_only = desktop_keys or custom_cycle or bool(os.environ.get("HICS_TEST_SWITCHER_KEYS"))
        def spawn_client(i, app_id=None):
            app=subprocess.Popen(['kitty','--class',app_id or 'org.hics.Switcher'+str(i),'--title','Switcher '+str(i),'-o','confirm_os_window_close=0','sleep','180'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL); processes.append(app)
        for i in range(2):spawn_client(i)
        wait(lambda:len(json.loads(ctl('-j','clients')))>=2,'Windows not mapped')
        qsenv=dict(env,QT_QPA_PLATFORM='wayland',**snapshot_qml_runtime(ROOT,base))
        qlog=(base/'shell.log').open('w'); qs=subprocess.Popen([QS,'-p',str(shell)],env=qsenv,stdout=qlog,stderr=subprocess.STDOUT); processes.append(qs)
        def state():
            r=subprocess.run([QS,'ipc','--pid',str(qs.pid),'call','switcherTest','state'],env=qsenv,capture_output=True,text=True,timeout=8)
            if r.returncode:return None
            try:return json.loads(r.stdout)
            except json.JSONDecodeError:raise AssertionError(r.stdout+'\n'+r.stderr+'\n'+(base/'shell.log').read_text()[-4000:])
        wait(lambda:(s:=state()) and s['stacking'] and s['candidates']>=2,lambda:(base/'shell.log').read_text()[-4000:])
        addresses=[w['address'] for w in json.loads(ctl('-j','clients'))]
        for address in addresses:
            ctl('eval','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+address)+')}))')
            wait(lambda:(s:=state()) and s['active']==address,'Shell did not observe focus')
        for clear in (() if keys_only else (False,True)):
            qs.terminate();qs.wait(timeout=6)
            if clear:
                ctl("eval","hl.plugin.hyprbars.clear_focus()")
                assert not json.loads(ctl("-j","activewindow")).get("address")
            qs=subprocess.Popen([QS,"-p",str(shell)],env=qsenv,stdout=qlog,stderr=subprocess.STDOUT)
            processes.append(qs)
            wait(lambda:(s:=state()) and s["ready"],"not ready")
            wait(lambda:(s:=state()) and s["active"]==addresses[-1] and s["ready"],lambda:"Focus lost on shell restart: "+str(state())+ctl("activewindow")[:130]+(base/"shell.log").read_text()[-1500:])
            assert json.loads(ctl("-j","activewindow"))["address"]==addresses[-1]
            print("PASS: shell restart with simulated seat loss" if clear else "PASS: shell restart retains active client",flush=True)
        fixture=ROOT/'tests/fixtures';
        for flag,suffix in [('client-header','.h'),('private-code','.c')]: subprocess.run(['wayland-scanner',flag,str(fixture/'virtual-keyboard.xml'),str(base/('virtual-keyboard'+suffix))],check=True)
        code=(fixture/'virtual-keyboard-stream.c').read_text().replace('if(sscanf(command,"key %u %u",&key,&state)==2)zwp_virtual_keyboard_v1_key(keyboard,++time,key,state);', '''if(sscanf(command,"key %u %u",&key,&state)==2) {
   zwp_virtual_keyboard_v1_key(keyboard,++time,key,state);
   static unsigned mods=0;
   if(key==29 || key==42 || key==56 || key==100 || key==125) {
    unsigned bit=1u<<xkb_keymap_mod_get_index(map,key==42 ? XKB_MOD_NAME_SHIFT : key==29 ? XKB_MOD_NAME_CTRL : key==125 && !getenv("HICS_TEST_REMAP_ALT") ? XKB_MOD_NAME_LOGO : XKB_MOD_NAME_ALT);
    mods=state ? mods|bit : mods&~bit;
    zwp_virtual_keyboard_v1_modifiers(keyboard,mods,0,0,0);
   }
  } else if(sscanf(command,"tap %u",&key)==1) {
   zwp_virtual_keyboard_v1_key(keyboard,++time,key,1);
   zwp_virtual_keyboard_v1_modifiers(keyboard,1u<<xkb_keymap_mod_get_index(map,XKB_MOD_NAME_ALT),0,0,0);
   zwp_virtual_keyboard_v1_key(keyboard,++time,15,1);
   zwp_virtual_keyboard_v1_key(keyboard,++time,key,0);
   zwp_virtual_keyboard_v1_modifiers(keyboard,0,0,0,0);
   zwp_virtual_keyboard_v1_key(keyboard,++time,15,0);
  }''').replace('struct xkb_rule_names names={.layout="us"};','struct xkb_rule_names names={.layout="us",.options=getenv("HICS_TEST_REMAP_ALT") ? "altwin:swap_lalt_lwin" : ""};')
        (base/'keyboard.c').write_text(code)
        flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','wayland-client','xkbcommon'],text=True))
        subprocess.run(['cc',str(base/'keyboard.c'),str(base/'virtual-keyboard.c'),'-I',str(base),*flags,'-o',str(base/'keyboard')],check=True)
        keyboard=subprocess.Popen([str(base/'keyboard')],env=env,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,bufsize=1); processes.append(keyboard); assert keyboard.stdout.readline().strip()=='ready'
        def send(key,pressed):
            keyboard.stdin.write(f'key {key} {pressed}\n');keyboard.stdin.flush();assert keyboard.stdout.readline().strip()=='ok'
        def tap(alt):
            keyboard.stdin.write(f'tap {alt}\n');keyboard.stdin.flush();assert keyboard.stdout.readline().strip()=='ok'
        def shortcut(alt=56,hold=0):
            send(alt,1);send(15,1)
            if hold: time.sleep(hold)
            send(alt,0);send(15,0)
        def active():return json.loads(ctl('-j','activewindow')).get('address')
        # A late menu request must never retarget the client that took focus.
        original_focus = active()
        assert original_focus in addresses
        for address, identity in [('0xdeadbeef', None), (original_focus, 'invalid')]:
            ctl('eval',f'hyprstack_layouts.action("minimize","{address}",{json.dumps(identity) if identity else "nil"})')
            assert active() == original_focus, 'Stale request minimized the active window'
        print('PASS: stale addresses and mismatched identities leave focus intact',flush=True)
        def profile(name, label):
            reply=subprocess.check_output([QS,"ipc","--pid",str(qs.pid),"call","switcherTest","applyProfile",name],env=qsenv,text=True,timeout=10).strip()
            assert reply==name,reply
            wait(lambda:any(b["description"]==label for b in json.loads(ctl("-j","binds"))),name+" not loaded")
            assert not ctl("configerrors"),ctl("configerrors")
        if desktop_keys:
            def meta(key=32):
                send(125,1); send(key,1); send(key,0); send(125,0)
            def locations():
                return {w['address']:w['workspace']['name'] for w in json.loads(ctl('-j','clients'))}
            def expect_hidden(*targets):
                wait(lambda:{a for a,ws in locations().items() if ws.startswith('special:hyprstack-minimized-')} == set(targets),
                     lambda:f'Expected hidden {targets}, got {locations()}',5)
            def activate(address):
                ctl('eval',f'hyprstack_layouts.action("dock-activate","{address}")')
                wait(lambda:active()==address, 'Dock did not activate '+address)
            first, second = addresses
            meta()
            expect_hidden(first, second)
            meta()
            expect_hidden()
            wait(lambda:active()==second, 'Show desktop lost keyboard focus',3)
            print('PASS: Super+D restores the previous foreground client',flush=True)
            meta(50) # Super+M
            expect_hidden(second)
            activate(first)
            meta()
            expect_hidden(first,second)
            activate(first)
            meta(50)
            expect_hidden(first,second)
            # Nothing visible. Neither manually minimized window belongs to Super+D.
            meta()
            activate(second)
            meta()
            expect_hidden(first,second)
            assert ctl('reload')=='ok'
            wait(lambda:any(b['description']=='Windows: Show desktop' for b in json.loads(ctl('-j','binds'))),'Bindings lost on reload')
            meta()
            expect_hidden(first)
            wait(lambda:active()==second,'No focus after reload',3)
            print('PASS: empty desktop, manual minimize and reload preserve the restore set',flush=True)
            activate(first)
            meta()
            expect_hidden(first,second)
            activate(second)
            meta()
            expect_hidden()
            assert active()==second,'Group restore stole focus from a newly selected client'
            meta(); meta()
            wait(lambda:active()==second,'Quick Super+D pair lost focus',3)
            expect_hidden()
            print('PASS: individual restore and rapid Super+D reversal',flush=True)
            ctl('eval','hl.dispatch(hl.dsp.window.move({workspace="2",follow=true}))')
            wait(lambda:locations().get(second)=='2','Missing second workspace')
            meta()
            expect_hidden(second)
            ctl('eval','hl.dispatch(hl.dsp.focus({workspace="1"}))')
            wait(lambda:active()==first,'Wrong client on the first desktop')
            meta()
            expect_hidden(first,second)
            meta()
            expect_hidden(second)
            ctl('eval','hl.dispatch(hl.dsp.focus({workspace="2"}))')
            meta()
            expect_hidden()
            wait(lambda:active()==second,'Second desktop lost focus')
            ctl('eval','hl.dispatch(hl.dsp.window.move({workspace="1",follow=true}))')
            wait(lambda:locations().get(second)=='1','Could not return from second workspace')
            print('PASS: independent Super+D groups on two numbered desktops',flush=True)
            toggle='hl.dispatch(hl.dsp.window.fullscreen_state({internal=2,client=2,action="toggle"}))'
            ctl('eval',toggle)
            wait(lambda:locations()[second].startswith('hics-fullscreen-'),'No fullscreen desktop')
            meta()
            expect_hidden(second)
            meta()
            expect_hidden()
            wait(lambda:locations()[second].startswith('hics-fullscreen-') and active()==second,'Fullscreen did not return',4)
            ctl('eval',toggle)
            wait(lambda:locations()[second]=='1','Fullscreen did not exit')
            print('PASS: Super+D from a dedicated fullscreen desktop',flush=True)
            ctl('eval','hl.dispatch(hl.dsp.window.move({workspace="special:test",follow=true}))')
            wait(lambda:locations().get(second)=='special:test','Missing scratchpad')
            meta()
            expect_hidden(second)
            meta()
            expect_hidden()
            assert locations()=={first:'1',second:'special:test'},locations()
            assert active()==second,'Scratchpad lost keyboard focus'
            print('PASS: Super+D isolates a special desktop from the underlying workspace',flush=True)
            profile("macos","Windows: Previous application window")
            app_id = 'org.hics.Group'
            ctl('eval','hl.dispatch(hl.dsp.focus({workspace="3"}))')
            for i in range(3):
                spawn_client(i+2,app_id)
            def group_windows():
                return sorted((w for w in json.loads(ctl('-j','clients')) if w['class']==app_id),
                              key=lambda w:int(w['stableId'],16))
            wait(lambda:len(group_windows())==3, 'Application windows missing')
            group = [w['address'] for w in group_windows()]
            activate(group[0])
            for step,index in ((-1,2),(1,0),(1,1),(-1,0)):
                if step<0: send(42,1)
                meta(41)
                if step<0: send(42,0)
                wait(lambda:active()==group[index], 'Wrong application cycle target',3)
            meta(35) # Super+H
            expect_hidden(*group)
            activate(group[0])
            meta(41)
            wait(lambda:active()==group[1], 'Cycle did not restore a minimized sibling')
            expect_hidden(group[2])
            meta(16) # Super+Q
            wait(lambda:set(locations())==set(addresses),'Close application affected other clients')
            print('PASS: macOS bidirectional application cycle, hide, restore and close',flush=True)
            raise SystemExit(0)
        def check_switcher_keys():
            for alt in (56,100):
                previous=active();send(alt,1);send(15,1);send(alt,0)
                wait(lambda:active()!=previous,'Alt release did not activate selection while Tab remained held')
                wait(lambda:(s:=state()) and not s['opened'],'Alt release did not close switcher while Tab remained held')
                send(15,0)
                for i in range(12):
                    previous=active()
                    shortcut(alt)
                    wait(lambda:active()!=previous,lambda:f'Window did not switch after fast release {alt}, iteration {i}: '+(base/'shell.log').read_text()[-4000:])
                    wait(lambda:(s:=state()) and not s['opened'],f'Switcher stuck after fast release {alt}, iteration {i}')
                send(alt,1);send(15,1);send(15,0)
                wait(lambda:(s:=state()) and s['opened'] and s['count']>=2,'Switcher did not open while holding Alt')
                send(alt,0);wait(lambda:(s:=state()) and not s['opened'],'Switcher did not close on Alt release')
                for i in range(10):
                    previous=active();tap(alt)
                    wait(lambda:active()!=previous,f'Batched Alt+Tab did not switch window: {alt}, iteration {i}')
                    wait(lambda:(s:=state()) and not s['opened'],'Switcher stuck after batched release')
            previous=active();send(56,1);send(15,1);send(15,0)
            wait(lambda:(s:=state()) and s['opened'],'Switcher did not open for Escape test')
            for code, last in [(102,False),(109,True),(104,False),(107,True)]:
                send(code,1);send(code,0)
                wait(lambda:(s:=state()) and s['opened'] and s['index']==(s['count']-1 if last else 0),
                     f'Switcher boundary navigation failed for key {code}')
            print('PASS: Alt+Tab Home, Page Down, Page Up and End on a single page',flush=True)
            first=state()['index'];send(15,1);send(15,0)
            wait(lambda:(s:=state()) and s['opened'] and s['index']!=first,'Repeated Tab did not change selection')
            send(1,1);send(1,0);send(56,0)
            wait(lambda:(s:=state()) and not s['opened'],'Escape did not close switcher')
            assert active()==previous,'Escape unexpectedly activated another window'
            send(56,1);send(15,1);send(15,0)
            wait(lambda:(s:=state()) and s['opened'],'Switcher did not open for keypad Enter')
            send(96,1);send(96,0)
            wait(lambda:(s:=state()) and not s['opened'] and active()!=previous,'Keypad Enter did not activate selection')
            send(56,0)
        if custom_cycle:
            def press(code):
                send(code,1);send(code,0)
            for mod,key in ((29,67),(125,87)):
                original=active()
                send(mod,1);press(key)
                wait(lambda:(s:=state()) and s['opened'] and s['selection']!=original,
                     f'Custom cycle did not open: {mod}, {key}',3)
                press(key)
                wait(lambda:state()['selection']==original,'Repeat did not use the custom key',3)
                send(key,1);send(mod,0)
                wait(lambda:not state()['opened'] and active()!=original,'Modifier release while cycle key held failed',3)
                send(key,0)
                assert ctl('submap')!='hyprstack-switcher'
            print('PASS: remapped Ctrl and Super cycles repeat and accept on early release',flush=True)
            original=active()
            send(29,1);send(42,1);press(67);send(42,0)
            wait(lambda:state()['opened'] and state()['selection']!=original,'Shift release accepted Ctrl+Shift+F9',3)
            send(29,0)
            wait(lambda:active()!=original and not state()['opened'],'Ctrl release did not accept reverse cycle',3)
            original=active();press(68)
            wait(lambda:active()!=original and not state()['opened'],'Single-key cycle did not activate immediately',3)
            assert ctl('submap')!='hyprstack-switcher'
            send(29,1);press(67)
            wait(lambda:state()['opened'],'Custom cycle did not reopen',3)
            press(1);send(29,0)
            wait(lambda:not state()['opened'],'Escape did not dismiss custom cycle',3)
            ctl('eval','hics_shortcuts.recording(true)')
            assert ctl('submap')=='hics-record'
            ctl('eval','hyprstack_layouts.end_switcher()')
            assert ctl('submap')=='hics-record','Late switcher close stole shortcut recording'
            ctl('eval','hics_shortcuts.recording(false)')
            assert ctl('submap')!='hics-record','Recording did not release its submap'
            ctl('eval','hics_shortcuts.recording(true); hics_shortcuts.recording(true)')
            assert ctl('submap')=='hics-record'
            press(1)
            wait(lambda:ctl('submap')!='hics-record','Escape did not release repeated recording',3)
            print('PASS: single-key cycle, Escape and unrelated shortcut submap ownership',flush=True)
            raise SystemExit(0)
        for flag,suffix in [('client-header','.h'),('private-code','.c')]:
            subprocess.run(['wayland-scanner',flag,str(fixture/'wlr-virtual-pointer-unstable-v1.xml'),str(base/('virtual-pointer'+suffix))],check=True)
        subprocess.run(['cc',str(fixture/'virtual-pointer.c'),str(base/'virtual-pointer.c'),'-I',str(base),*flags,'-o',str(base/'pointer')],check=True)
        pointer=subprocess.Popen([str(base/'pointer')],env=dict(env,HYPRSTACK_POINTER_HEIGHT='900'),stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,bufsize=1)
        processes.append(pointer)
        assert pointer.stdout.readline().strip()=='ready'
        def point(op,x,y):
            pointer.stdin.write(f'{op} {x} {y}\n');pointer.stdin.flush()
            assert pointer.stdout.readline().strip()=='ok'
        if keys_only:
            check_switcher_keys()
            original=active()
            ctl('eval','hyprstack_layouts.action("minimize")')
            wait(lambda:any(w['address']==original and w['workspace']['name'].startswith('special:hyprstack-minimized-')
                            for w in json.loads(ctl('-j','clients'))),'Minimize failed')
            send(56,1);send(15,1);send(15,0)
            wait(lambda:'minimized frame received' in (base/'shell.log').read_text(),'No minimized preview')
            wait(lambda:(s:=state()) and not s['active'] and s['selection']==original,
                 lambda:'First Alt+Tab skipped the last minimized window: '+str(state()))
            send(56,0)
            wait(lambda:active()==original and not state()['opened'],'Minimized window not restored')
            print('PASS: minimized preview and restore on Alt release',flush=True)
            total=18
            for i in range(2,total):spawn_client(i)
            wait(lambda:state()['candidates']==total,'Missing multi-page clients')
            send(56,1);send(15,1);send(15,0)
            wait(lambda:state()['count']==total,'Incomplete switcher grid')
            send(102,1);send(102,0)
            wait(lambda:state()['index']==0,'Home did not select the first window')
            send(109,1);send(109,0)
            page=wait(lambda:(s:=state()) and 0<s['index']<total-1 and s,lambda:'Page Down failed '+str(state()['index']))
            def privacy(enabled):
                result=subprocess.check_output([QS,'ipc','--pid',str(qs.pid),'call','switcherTest','privacy',enabled],
                                               env=qsenv,text=True,timeout=8)
                assert result.strip()==enabled,result
            privacy('true')
            send(111,1);send(111,0)
            send(102,1);send(102,0)
            wait(lambda:state()['index']==0,'Private switcher stopped responding')
            send(109,1);send(109,0)
            wait(lambda:state()['selection']==page['selection'],'Private selection lost')
            assert state()['count']==total
            privacy('false')
            send(111,1)  # Alt+Delete, held past keyboard repeat delay
            wait(lambda:(s:=state()) and s['count']==total-1 and s['selection'] and s['selection']!=page['selection'],
                 'Closed client remained selected')
            time.sleep(.85)
            send(111,0)
            assert state()['count']==total-1 and active()==page['active'], 'Delete repeated or closed the active client'
            send(104,1);send(104,0)
            wait(lambda:state()['index']==0,'Page Up did not return to first window')
            wait(lambda:state()['offset']<1,'Home row not visible')
            selected=state()['selection']
            point('move',520,450)
            point('wheel',0,12)
            wait(lambda:state()['offset']>180,'Could not scroll past selected row',4)
            wait(lambda:not state()['moving'],'Wheel scroll did not settle')
            send(111,1);send(111,0)  # Do not close a selected window hidden above the viewport.
            point('button',274,1);point('button',274,0)
            wait(lambda:state()['count']==total-2,'Middle click did not close the hovered card',5)
            assert state()['selection']==selected
            assert state()['offset']>10,'Closing hovered card snapped back to keyboard selection'
            send(102,1);send(102,0)
            wait(lambda:state()['offset']<1,'Keyboard did not resume tracking the selected window')
            send(1,1);send(1,0);send(56,0)
            print('PASS: keypad Enter, paging, off-screen Delete guard and middle-click scroll retention',flush=True)
            raise SystemExit(0)
        point("move",220,330)
        send(125,1);send(56,1);point("button",272,1)
        wait(lambda:state()["drawing"],lambda:"chalk missing "+str(state())+(base/"shell.log").read_text()[-900:],3)
        point("move",450,330);point("wheel",0,1)
        wait(lambda:state()["colour"]!=0,"wheel not captured",3)
        point("move",700,330);send(56,0);send(125,0);point("button",272,0)
        wait(lambda:not state()["drawing"] and state()["ink"]>=2,"stroke not finished",3)
        assert 'hics-chalk' in ctl("layers")
        from PIL import Image
        def screenshot():
            path=base/"overlay.png"
            subprocess.run(["grim","-l","0",str(path)],env=env,timeout=4,check=True)
            with Image.open(path) as image:
                return image.convert("RGB")
        def redStroke():
            image=screenshot()
            return any(r>210 and g<140 and b<140 for r,g,b in (image.getpixel((535,y)) for y in range(326,335)))
        wait(redStroke,lambda:"Missing chalk in capture "+(base/"shell.log").read_text()[-1000:],4)
        send(125,1);send(56,1);send(44,1);send(44,0);send(56,0);send(125,0)
        wait(lambda:'hics-chalk' not in ctl("layers"),"undo did not release overlay",3)
        print("PASS: draw, wheel, early modifier release and undo",flush=True)
        for mode,start,end in [("openClip",(690,565),(220,320)),("openFreezeClip",(220,320),(690,565))]:
            baseline=screenshot().crop((220,320,690,565))
            before=(base/"shell.log").stat().st_size
            def pickerLog():return (base/"shell.log").read_text()[before:]
            subprocess.run([QS,"ipc","--pid",str(qs.pid),"call","picker",mode],env=qsenv,check=True,timeout=6)
            wait(lambda:"hyprstack-area-picker" in ctl("layers"),lambda:pickerLog()[-900:],6)
            point("move",*start);point("button",272,1);point("move",*end)
            wait(lambda:"ROPE_SETTLED" in pickerLog(),lambda:"No settling: "+pickerLog()[-1300:],4)
            point("button",272,0)
            wait(lambda:"PICKER_RESULT" in pickerLog(),lambda:pickerLog()[-1000:],6)
            path=Path(pickerLog().split("PICKER_RESULT ")[-1].splitlines()[0].removeprefix("file://"))
            with Image.open(path) as shot:
                assert shot.size==(470,245),(mode,shot.size)
                from PIL import ImageChops,ImageStat
                diff=ImageStat.Stat(ImageChops.difference(baseline,shot.convert("RGB"))).mean
                assert max(diff)<5,(mode,"capture differs from desktop",diff)
            with Image.open(base/"rope.png") as rope:
                assert rope.size==shot.size and len(rope.crop((8,0,460,3)).getcolors(2000))>=3
            path.unlink()
            wait(lambda:"hyprstack-area-picker" not in ctl("layers"),"Picker did not release seat")
        print("PASS: live and frozen rope capture in both drag directions",flush=True)
        # Private Wayland display only. Exercise a real image selection and
        # verify delivery in a Qt text field, not just activewindow metadata.
        assert env['WAYLAND_DISPLAY'] != os.environ.get('WAYLAND_DISPLAY')
        origin=active()
        field=base/'input.py'
        field.write_text("""from PySide6.QtWidgets import QApplication,QLineEdit
from PySide6.QtGui import QKeySequence
from pathlib import Path
import sys
app=QApplication([])
class Field(QLineEdit):
 def keyPressEvent(self,event):
  if event.matches(QKeySequence.Paste):
   image=app.clipboard().image()
   if not image.isNull():Path(sys.argv[1]).write_text(str(image.width()))
  else:super().keyPressEvent(event)
edit=Field()
edit.textChanged.connect(lambda text:Path(sys.argv[2]).write_text(text))
edit.show()
app.exec()
""")
        pasted,typed=base/'pasted',base/'typed'
        ctl('eval','hl.dispatch(hl.dsp.focus({workspace="2"}))')
        wait(lambda:json.loads(ctl('-j','activeworkspace'))['id']==2,'No second workspace')
        client=subprocess.Popen(['python3',str(field),str(pasted),str(typed)],env=dict(env,QT_QPA_PLATFORM='wayland'))
        processes.append(client)
        wait(lambda:json.loads(ctl('-j','activewindow')).get('pid')==client.pid,'Qt field not focused')
        target=active()
        wait(lambda:state()['active']==target and state()['candidates']==3,'Missing Qt switcher candidate')
        wait(lambda:json.loads(ctl('-j','activewindow')).get('workspace',{}).get('id')==2,'Missing second workspace')
        ctl('eval','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+origin)+')}))')
        wait(lambda:state()['active']==origin,'Source did not regain focus')
        before=(base/'shell.log').stat().st_size
        subprocess.run([QS,"ipc","--pid",str(qs.pid),"call","picker","openClip"],env=qsenv,check=True,timeout=6)
        wait(lambda:"hyprstack-area-picker" in ctl("layers"),'No capture layer')
        point('move',220,320);point('button',272,1);point('move',690,565)
        wait(lambda:"ROPE_SETTLED" in pickerLog(),'Selection did not settle')
        point('button',272,0)
        wait(lambda:"PICKER_RESULT" in pickerLog(),'Capture failed')
        clip=Path(pickerLog().split("PICKER_RESULT ")[-1].splitlines()[0].removeprefix("file://"))
        subprocess.run(['python3',str(shell/'assets/notification_tools.py'),'action','copy',str(clip),str(clip)],env=env,check=True,timeout=6)
        clip.unlink()
        shortcut()
        wait(lambda:active()==target,lambda:'Wrong Alt+Tab target '+str(state()),4)
        send(29,1);send(47,1);send(47,0);send(29,0)
        wait(lambda:pasted.exists() and pasted.read_text()=='470','Qt did not receive Ctrl+V with PNG',3)
        send(30,1);send(30,0)
        wait(lambda:typed.exists() and typed.read_text()=='a','Qt lost first text key',3)
        print('PASS: capture, PNG copy, cross-workspace Alt+Tab, Qt paste and typing',flush=True)
        plugin=base/'fault.so'
        flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','hyprland'],text=True))
        subprocess.run(['c++','-std=c++23','-shared','-fPIC','-fno-gnu-unique',str(fixture/'keyboard-focus-fault.cpp'),*flags,'-o',str(plugin)],check=True)
        assert ctl('plugin','load',str(plugin))=='ok'
        ctl('eval','hl.plugin.hics_input_test.drop_resource()')
        send(48,1);send(48,0)
        wait(lambda:typed.read_text()=='ab','Wayland seat resource loss swallowed first key',3)
        print('PASS: Wayland seat resource recovery on first key',flush=True)
        ctl('eval','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+origin)+')}))')
        wait(lambda:active()==origin,'Missing original client')
        ctl('eval','hl.plugin.hics_input_test.remember()')
        ctl('eval','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+target)+')}))')
        wait(lambda:active()==target,'Missing Qt client')
        ctl('eval','hl.plugin.hics_input_test.stale()')
        send(46,1);send(46,0)
        wait(lambda:typed.read_text()=='abc','Stale client binding swallowed first key',3)
        print('PASS: stale seat binding repaired',flush=True)
        (base/'config/hics/dock.json').write_text('{"enabled":true,"position":"bottom","iconSize":44}')
        # Real pointer clicks from an XWayland window on workspace 1 to
        # a native Qt text field on workspace 2. Keep the pointer over the dock.
        import re
        children=subprocess.check_output(['ps','--ppid',str(compositor.pid),'-o','args='],text=True)
        display=re.search(r'Xwayland\s+(:\d+)',children)
        assert display and display.group(1)!=os.environ.get('DISPLAY')
        subprocess.run(['cc',str(fixture/'x11-csd-drag.c'),'-lxcb','-o',str(base/'xclient')],check=True)
        ctl('eval','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+origin)+')}))')
        xapp=subprocess.Popen([str(base/'xclient')],env=dict(env,DISPLAY=display.group(1)),stdout=subprocess.DEVNULL)
        processes.append(xapp)
        wait(lambda:json.loads(ctl('-j','activewindow')).get('pid')==xapp.pid,'X11 source missing')
        xaddr=active()
        wait(lambda:len(state()['tasks'])==4,'Dock not ready')
        time.sleep(.65)
        def click_task(address):
            def button():
                return next((b for b in state()['tasks'] if address in b['ids'] and b['y']<900),None)
            b=wait(button,lambda:str(state()['tasks']),4)
            point('move',round(b['x']),round(b['y']))
            point('button',272,1);point('button',272,0)
            wait(lambda:active()==address,lambda:str(state()),3)
        for i in range(10):
            if i:click_task(xaddr)
            click_task(target)
            send(32,1);send(32,0)
            wait(lambda:typed.read_text()=='abc'+'d'*(i+1),f'First key lost on dock switch {i}',2)
        print('PASS: cross-workspace X11 to Qt dock clicks deliver the first key',flush=True)
        # Reproduce owner=layer, mode=2 while the Qt client remains active.
        assert ctl('repl','return hl.plugin.hics_input_test.background()')=='true'
        send(18,1);send(18,0)
        wait(lambda:typed.read_text()=='abc'+'d'*10+'e','Desktop stole keyboard input',2)
        assert active()==target
        print('PASS: first key after unsolicited desktop focus',flush=True)
        point('move',80,720)
        point('button',272,1);point('button',272,0)
        wait(lambda:not active(),'Explicit desktop click did not release window focus',2)
        send(33,1);send(33,0)
        assert ctl('repl','return hl.plugin.hics_input_test.focused_layer()')=='hyprstack-background'
        assert typed.read_text()=='abc'+'d'*10+'e'
        print('PASS: intentional desktop click keeps keyboard input',flush=True)
        xapp.terminate();xapp.wait(timeout=4)
        (base/'config/hics/dock.json').write_text('{"enabled":false}')
        client.terminate();client.wait(timeout=4)
        ctl('eval','hl.dispatch(hl.dsp.focus({window=hl.get_window('+json.dumps('address:'+origin)+')}))')
        wait(lambda:state()['active']==origin,'Source not restored')
        def launcher_key(key,keep=False):
            send(125,1);send(key,1);send(key,0);send(125,0)
            wait(lambda:(s:=state()) and s['launcher'],lambda:'Launcher did not open: '+str(state()))
            wait(lambda: state()["launcherReady"], "Launcher did not become visible",4)
            wait(lambda: state()["focus"],lambda:"No focus "+str(state())+(base/"shell.log").read_text()[-1300:],4)
            if keep:return
            send(1,1);send(1,0)
            wait(lambda:(s:=state()) and not s['launcher'],lambda:"Launcher did not close: "+str(state())+(base/"shell.log").read_text()[-1500:],3)
        send(125,1)
        wait(lambda:(s:=state()) and s["help"],lambda:"No held Super help: "+str(state()))
        wait(lambda:"hyprstack-shortcut-help" in ctl("layers"),"Help surface did not map")
        send(125,0)
        send(1,1);send(1,0)
        wait(lambda:(s:=state()) and not s["help"] and not s["dashboard"],lambda:"After Super release: "+str(state()),4)
        wait(lambda:"hyprstack-shortcut-help" not in ctl("layers"),"Help remained visible")
        send(125,1);send(60,1);send(60,0);send(125,0)
        wait(lambda:(s:=state()) and s["hint"],lambda:"Shortcut hints did not start: "+str(state())+str(ctl("configerrors")),4)
        wait(lambda:"hyprstack-shortcut-hint" in ctl("layers"),"Shortcut hint surface did not map",1)
        def rendered_hint():
            from PIL import Image
            layers=json.loads(ctl("-j","layers"))
            box=next((w for m in layers.values() for group in m["levels"].values() for w in group if w["namespace"]=="hyprstack-shortcut-hint"),None)
            if not box or box["w"]<60 or box["h"]<12:return False
            subprocess.run(["grim",str(base/"hint.png")],env=env,check=True)
            with Image.open(base/"hint.png") as im:
                region=im.crop((box["x"]+12,box["y"]+6,box["x"]+box["w"]-12,box["y"]+box["h"]-6)).convert("L")
                low,high=region.getextrema()
                return high-low>90
        wait(rendered_hint,"Shortcut hint did not render contrasting pixels",1.5)
        send(29,1);send(33,1);send(33,0);send(29,0)
        wait(lambda:"CTRL + F" in state()["hint"],"No Ctrl+F hint",2)
        launcher_key(57)
        wait(lambda:"SPACE" in state()["hint"].upper(),lambda:"No hint: "+str(state())+str([b for b in json.loads(ctl("-j","binds")) if b["key"].upper()=="SPACE"]),3)
        print("PASS: held Super and shortcut hints",flush=True)
        def run_tool(keys,expected):
            launcher_key(57,True)
            for key in keys:
                send(key,1);send(key,0)
            wait(lambda:state().get("tool")==expected,lambda:"tool "+expected+" "+str(state())+(base/"shell.log").read_text()[-1300:],4)
            send(28,1);send(28,0)
            wait(lambda:not state()["launcher"],"Tool did not close launcher")
        run_tool([46,35,30,38,37],"draw")
        wait(lambda:"hics-chalk" in ctl("layers"),lambda:"No drawing overlay "+(base/"shell.log").read_text()[-1000:],4)
        point("move",250,270);point("button",272,1);point("move",430,340);point("button",272,0)
        wait(lambda:state()["ink"]>0,"Drawing through launcher failed")
        send(1,1);send(1,0)
        wait(lambda:not state()["interactive"],"Drawing still intercepts clicks")
        run_tool([46,38,18,30,19],"clear")
        wait(lambda:"hics-chalk" not in ctl("layers"),"Clear did not release drawing surface")
        run_tool([31,46,19,18,18,49,31,35,24,20],"freeze")
        wait(lambda:"hyprstack-area-picker" in ctl("layers"),"Screenshot picker not launched",5)
        send(1,1);send(1,0)
        wait(lambda:"hyprstack-area-picker" not in ctl("layers"),"Picker remained visible")
        run_tool([19,18,46,24,19,32],"record")
        wait(lambda:"TEST_RECORD" in (base/"shell.log").read_text(),"Recorder not invoked")
        print("PASS: launch drawing, clear, screenshot and recording from ordinary search",flush=True)
        reset = subprocess.check_output([QS,'ipc','--pid',str(qs.pid),'call','switcherTest','resetLauncher'],env=qsenv,text=True,timeout=10).strip()
        assert reset=='ok', reset
        wait(lambda:any(b['key']=='D' and not b['release'] and b['description']=='Shell: Open launcher' for b in json.loads(ctl('-j','binds'))),'Launcher reset failed')
        launcher_key(32)
        print('PASS: remapped Super+Space and default Super+D',flush=True)
        def current(): return json.loads(ctl('-j','activewindow'))
        original=current()
        expected=state()["candidates"]
        ctl('eval','hl.dispatch(hl.dsp.window.move({workspace="special:special",follow=true}))')
        wait(lambda:current().get("workspace",{}).get("name")=="special:special","Special layer did not open")
        send(56,1);send(15,1);send(15,0)
        wait(lambda:(s:=state()) and s["opened"] and s["count"]==expected and s["selection"]!=original["address"],"Special window missing from Alt+Tab")
        send(56,0)
        wait(lambda:active() in addresses and active()!=original["address"] and not state()["opened"],"Could not focus ordinary desktop")
        shortcut()
        wait(lambda:active()==original["address"] and not state()["opened"],"Alt+Tab failed to reopen special desktop")
        ctl('eval','hl.dispatch(hl.dsp.window.move({workspace="1",follow=true}))')
        wait(lambda:active()==original["address"] and current().get("workspace",{}).get("name")=="1","Missing ordinary window after return")
        print("PASS: Alt+Tab round trip through special:special",flush=True)
        original=current()
        toggle='hl.dispatch(hl.dsp.window.fullscreen_state({internal=2,client=2,action="toggle"}))'
        ctl('eval',toggle)
        wait(lambda:current().get('workspace',{}).get('name','').startswith('hics-fullscreen-'),'No dedicated workspace')
        ctl('eval',toggle)
        wait(lambda:all(current().get(k)==original.get(k) for k in ('address','workspace','at','size','fullscreen')),'Original geometry not restored')
        ctl('eval','hyprstack_layouts.action("minimize")')
        wait(lambda:any(w['workspace']['name'].startswith('special:hyprstack-minimized-') for w in json.loads(ctl('-j','clients'))),'Minimize failed')
        send(56,1);send(15,1);send(15,0)
        wait(lambda:'minimized frame received' in (base/'shell.log').read_text(),'No minimized preview')
        wait(lambda:(s:=state()) and not s['active'] and s['selection']==original['address'],
             lambda:'Stale fullscreen focus after minimize: '+str(state()))
        send(56,0)
        wait(lambda:active()==original['address'],'Could not restore minimized window')
        print('PASS: fullscreen round trip and minimized Alt+Tab capture',flush=True)
        check_switcher_keys()
        send(56,1);send(15,1);send(15,0)
        wait(lambda:(s:=state()) and s['opened'],'Switcher did not open for pointer activation')
        subprocess.run([QS,'ipc','--pid',str(qs.pid),'call','switcherTest','accept'],env=qsenv,check=True,capture_output=True,timeout=8)
        send(56,0);wait(lambda:(s:=state()) and not s['opened'],'Pointer activation did not close switcher')
        previous=active();shortcut();wait(lambda:active()!=previous,'Switcher did not reopen after pointer activation')
        settings.write_text(json.dumps({"shortcuts":{"overrides":{"Shell: Open launcher\n":{"keys":["SUPER + L"]}}}}))
        profile("windows","Windows: Show desktop")
        launcher_key(38)
        settings.write_text(json.dumps({"shortcuts":{"overrides":{}}}))
        profile("windows","Windows: Show desktop")
        wait(lambda:any(b["key"]=="Space" and b["description"]=="Shell: Open launcher" for b in json.loads(ctl("-j","binds"))),"profile default missing")
        launcher_key(57)
        profile("macos","Windows: Hide application")
        previous=active();shortcut(125)
        wait(lambda:active()!=previous,"Super+Tab did not switch")
        wait(lambda:not state()["opened"],"Super+Tab stuck")
        profile("hics","Shell: Open launcher")
        wait(lambda:any(b["key"]=="D" and b["description"]=="Shell: Open launcher" for b in json.loads(ctl("-j","binds"))),"Default not restored")
        print("PASS: Windows and macOS shortcuts, Super+Tab and profile reset",flush=True)
        keyboard.terminate();keyboard.wait(timeout=4)
        ctl('eval','hl.config({input={kb_options="altwin:swap_lalt_lwin"}})')
        keyboard=subprocess.Popen([str(base/'keyboard')],env=dict(env,HICS_TEST_REMAP_ALT='1'),stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,bufsize=1);processes.append(keyboard);assert keyboard.stdout.readline().strip()=='ready'
        previous=active();shortcut(125)
        wait(lambda:active()!=previous,'Remapped Alt+Tab did not activate the selected window')
        wait(lambda:(s:=state()) and not s['opened'],'Remapped Alt+Tab left switcher open')
        print('PASS: fast and held left/right Alt+Tab close the switcher')
    finally:
        for p in reversed(processes):
            if p.poll() is None:p.terminate()
        for p in reversed(processes):
            try:p.wait(timeout=4)
            except subprocess.TimeoutExpired:p.kill();p.wait()
