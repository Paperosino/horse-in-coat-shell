#!/usr/bin/env python3
"""Special workspaces must follow stacking without exposing minimized windows."""
import json, os, shutil, subprocess, tempfile, time
from pathlib import Path
from integration_support import require_wayland_session, resize_nested_compositor

require_wayland_session()
ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='hics-special-stacking-') as directory:
    base=Path(directory); (base/'config/hics').mkdir(parents=True); (base/'native').mkdir()
    (base/'config/hics/layouts.json').write_text('{"mode":"stacking"}')
    native=Path(os.environ.get('HICS_TEST_NATIVE_DIR','/usr/share/hics/native'))
    for name in ('libhics-render-dispatch.so','hics-bars.so','hics-window-management.so','libspatialoverview.so'):
        shutil.copy2(native/name,base/'native'/name)
    lua=base/'config.lua'
    lua.write_text('package.path='+json.dumps(str(ROOT/'shell/assets/hyprland/config/?.lua')+';')+'..package.path\n'
        'package.preload["scheme.current"]=function()return require("scheme.default")end\n'
        'hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n'+
        ''.join('dofile('+json.dumps(str(ROOT/path))+')\n' for path in (
            'shell/assets/hyprland/config/hyprland/animations.lua',
            'shell/assets/hyprland/config/hyprland/gestures.lua',
            'shell/assets/hyprland/layouts.lua')))
    config=base/'bus.conf';config.write_text('<busconfig><type>session</type><listen>unix:tmpdir='+str(base)+'</listen><policy context="default"><allow send_destination="*"/><allow receive_sender="*"/><allow own="*"/></policy></busconfig>')
    processes=[];env=dict(os.environ,AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(base/'config'),XDG_DATA_HOME=str(base/'data'),XDG_STATE_HOME=str(base/'state'),XDG_CACHE_HOME=str(base/'cache'),HYPRSTACK_DATA_DIR=str(base));env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
    def wait(check,what):
        end=time.monotonic()+10
        while time.monotonic()<end:
            value=check()
            if value:return value
            time.sleep(.1)
        raise AssertionError(what)
    try:
        bus=subprocess.Popen(['dbus-daemon','--nofork','--print-address=1','--config-file='+str(config)],stdout=subprocess.PIPE,text=True);processes.append(bus);env['DBUS_SESSION_BUS_ADDRESS']=bus.stdout.readline().strip()
        with (base/'compositor.log').open('w') as log: compositor=subprocess.Popen(['Hyprland','--config',str(lua)],env=env,stdout=log,stderr=subprocess.STDOUT)
        processes.append(compositor)
        def instance():return next((i for i in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if i['pid']==compositor.pid),None)
        nested=wait(instance,'nested compositor');resize_nested_compositor(compositor.pid)
        env.update(WAYLAND_DISPLAY=nested['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=nested['instance'])
        def ctl(*args):
            result=subprocess.run(["hyprctl","-i",nested["instance"],*args],env=env,text=True,capture_output=True,timeout=10)
            assert result.returncode==0, result.stdout+result.stderr
            return result.stdout.strip()
        def window(pid):return next((w for w in json.loads(ctl('-j','clients')) if w['pid']==pid),None)
        ctl('eval','hl.dispatch(hl.dsp.focus({workspace="special:music"}))')
        apps=[]
        for num in range(2):
            p=subprocess.Popen(['kitty','--class','org.hics.SpecialFixture'+str(num),'-o','confirm_os_window_close=0','sleep','120'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);apps.append(p);processes.append(p)
            wait(lambda:window(p.pid),'special window did not map')
        def floating():return all((w:=window(p.pid)) and w['floating'] and w['workspace']['name']=='special:music' for p in apps)
        wait(floating,'special windows remained tiled in stacking')
        print('PASS: special workspace windows float in stacking',flush=True)
        def snapshot():
            return json.loads(ctl('repl','return hyprstack_layouts.overview_snapshot("WAYLAND-1")'))
        def special_scene():
            scene=snapshot()
            items=[w for w in scene['windows'] if w['appId'].startswith('org.hics.SpecialFixture')]
            assert len(items)==2 and len({w['workspace'] for w in items})==1,scene
            wid=items[0]['workspace']
            assert wid<0 and scene['workspaces'].count(wid)==1,scene
            return scene,items,wid
        scene,items,wid=special_scene()
        assert scene['workspace']==wid,scene
        print('PASS: separate active overview card for the special desktop',flush=True)
        target=window(apps[0].pid)
        def action(op):ctl('eval','hyprstack_layouts.action('+json.dumps(op)+','+json.dumps(target['address'])+','+json.dumps(target['stableId'])+')')
        preferences=base/'config/hics/layouts.json'
        # Holding the old inode open prevents reuse across several atomic saves.
        with preferences.open() as initial:
            for _ in range(3):action('remember-stacking')
            assert os.path.samestat(os.fstat(initial.fileno()),preferences.stat()),'Window geometry rewrote layout settings'
        before=preferences.read_bytes()
        staging=preferences.with_suffix('.json.tmp')
        staging.symlink_to('/dev/full')
        try:
            assert ctl('repl','return (pcall(hyprstack_layouts.configure,{stackSnapAssist=false}))')=='false'
            assert preferences.read_bytes()==before,'Failed write replaced good preferences'
        finally:
            staging.unlink(missing_ok=True)
        print('PASS: buffered write failure leaves the settings file intact',flush=True)
        runtime=Path(env['XDG_RUNTIME_DIR'])/('hics-layouts-'+nested['instance']+'.json')
        with runtime.open() as initial:
            ctl('eval','hyprstack_layouts.configure({stackSnapAssist=false})')
            assert os.path.samestat(os.fstat(initial.fileno()),runtime.stat()),'Settings rewrote window records'
        assert json.loads(preferences.read_text())['stackSnapAssist'] is False
        with preferences.open() as initial:
            ctl('eval','hyprstack_layouts.configure({stackSnapAssist=false})')
            assert os.path.samestat(os.fstat(initial.fileno()),preferences.stat()),'Unchanged preference rewritten'
        ctl('eval','hyprstack_layouts.configure({stackSnapAssist=true})')
        print('PASS: geometry and unchanged options leave layout settings untouched',flush=True)
        action('minimize')
        wait(lambda:(w:=window(apps[0].pid)) and w['workspace']['name'].startswith('special:hyprstack-minimized-'),'special window did not minimize')
        assert sum(w["minimized"] for w in special_scene()[1])==1
        action('dock-activate')
        wait(floating,'minimized special window did not return to its own workspace')
        print('PASS: special workspace window minimizes and restores in place',flush=True)
        action('maximize-set')
        wait(lambda:window(apps[0].pid)['fullscreenClient']==1,'Special window did not maximize')
        ctl('eval','hyprstack_layouts.set_mode("scrolling")')
        wait(lambda:all((w:=window(p.pid)) and not w['floating'] and w['workspace']['name']=='special:music' for p in apps),'special windows did not return to scrolling')
        ctl('eval','hyprstack_layouts.set_mode("stacking")')
        wait(floating,'special windows did not return to stacking')
        assert json.loads(preferences.read_text())['mode']=='stacking'
        wait(lambda:window(apps[0].pid)['fullscreenClient']==1,'Special window lost its maximized state')
        action('maximize-unset')
        wait(lambda:window(apps[0].pid)['size']==target['size'],'Lost original special window size')
        print('PASS: special workspace follows mode transitions',flush=True)
        ctl('eval','hl.dispatch(hl.dsp.workspace.toggle_special("music"))')
        def special_open():return bool(json.loads(ctl('-j','monitors'))[0]['specialWorkspace']['name'])
        wait(lambda:not special_open(),'special workspace did not close')
        ctl('eval','hyprstack_layouts.set_mode("scrolling")')
        assert not special_open(),'switching to scrolling reopened a hidden special workspace'
        ctl('eval','hyprstack_layouts.set_mode("stacking")')
        assert not special_open(),'switching to stacking reopened a hidden special workspace'
        print('PASS: layout changes do not reveal hidden special workspace',flush=True)
        scene,items,wid=special_scene()
        assert scene['workspace']!=wid
        ctl('eval',f'hyprstack_layouts.overview_activate("","",{wid},"WAYLAND-1")')
        wait(special_open,'clicking the special card did not reveal its windows')
        ctl('eval',f'hyprstack_layouts.overview_activate("","",{scene["workspace"]},"WAYLAND-1")')
        wait(lambda:not special_open(),'ordinary card did not dismiss the special workspace')
        action('activate')
        wait(lambda:special_open() and json.loads(ctl('-j','activewindow')).get('address')==target['address'],'activating a special client lost focus')
        ctl('eval','hl.dispatch(hl.dsp.workspace.toggle_special("music"))')
        wait(lambda:not special_open(),'could not hide special layer after activation')
        print('PASS: card and switcher activation across both layers',flush=True)
        ctl('eval','hyprstack_layouts.set_overview(true)')
        def drop(destination, origin, other=None):
            address,identity=(other['address'],other['stableId']) if other else ('','')
            command=f'hyprstack_layouts.overview_drag_drop("{target["address"]}","{address}",{destination},"WAYLAND-1","{target["stableId"]}","{identity}",{origin})'
            return ctl('repl','return ('+command+')')
        desktop=scene['workspace']
        def pick(ws,identity=target['stableId']):
            ctl('eval',f'hyprstack_layouts.overview_activate("{target["address"]}","{identity}",{ws},"WAYLAND-1")')
        assert drop(desktop,desktop)=='false','stale source workspace was accepted'
        assert drop(desktop,wid,{'address':'0x1','stableId':'1'})=='false','missing target treated as a desktop drop'
        assert window(apps[0].pid)['workspace']['name']=='special:music'
        print('PASS: stale drop requests cannot move a window',flush=True)
        for destination,origin in ((desktop,wid),(wid,desktop)):
            assert drop(destination,origin)=='true'
            wait(lambda:any(w['address']==target['address'] and w['workspace']==destination for w in snapshot()['windows']),'drop did not reach card')
            assert not special_open(),'dragging a window revealed the target'
        assert drop(desktop,wid)=='true'
        action('maximize-set')
        wait(lambda:window(apps[0].pid)['fullscreenClient']==1,'Could not maximize on ordinary desktop')
        full=window(apps[0].pid)
        other=window(apps[1].pid)
        assert full['size']!=other['size']
        assert drop(wid,desktop,other)=='true'
        moved=window(apps[0].pid)
        assert moved['workspace']['name']=='special:music'
        assert moved['size']==full['size'] and moved['fullscreenClient']==1,('Cross-desktop drop lost maximized geometry',full['size'],moved['size'])
        assert not special_open(),'Drop revealed the target workspace'
        action('maximize-unset')
        wait(lambda:window(apps[0].pid)['size']==target['size'],'Cross-desktop drop lost restore geometry')
        print('PASS: cross-desktop drop keeps maximized placement and restore size',flush=True)
        assert drop(desktop,wid)=='true'
        snap_args=','.join(json.dumps(arg) for arg in (target['address'],target['stableId'],'bottom-right','WAYLAND-1'))
        assert ctl('repl','return hyprstack_layouts.snap('+snap_args+')')=='true'
        corner=window(apps[0].pid)
        assert corner['at'][0]==640 and corner['size'][0]==640
        assert drop(wid,desktop,other)=='true'
        moved=window(apps[0].pid)
        assert moved['at']==corner['at'] and moved['size']==corner['size'] and not special_open()
        action('drag-restore')
        wait(lambda:window(apps[0].pid)['size']==target['size'],'Cross-desktop drop lost pre-snap size')
        print('PASS: cross-desktop drop preserves the corner and pre-snap size',flush=True)
        action('minimize')
        def minimized_on(workspace):
            return any(w['address']==target['address'] and w['minimized'] and w['workspace']==workspace
                       for w in snapshot()['windows'])
        wait(lambda:minimized_on(wid),'special window was not hidden')
        assert drop(desktop,wid)=='true' and minimized_on(desktop)
        assert drop(desktop,wid)=='false','old special card still owned the minimized window'
        assert drop(wid,desktop)=='true' and minimized_on(wid)
        assert not special_open(),'drop revealed a hidden special workspace'
        print('PASS: minimized drops use the return desktop and keep clients hidden',flush=True)
        wait(lambda:window(apps[0].pid)['workspace']['name'].startswith('special:hyprstack-minimized-'),'client still animating')
        pick(wid)
        wait(lambda:special_open() and minimized_on(wid),'minimized selection lost its special desktop')
        assert drop(desktop,wid)=='true'
        pick(desktop)
        wait(lambda:not special_open() and minimized_on(desktop),'minimized selection left the special desktop over the ordinary one')
        assert drop(wid,desktop)=='true'
        pick(wid,'0')
        assert not special_open(),'a stale identity was treated as a desktop click'
        print('PASS: minimized selections switch layers without restoring the window',flush=True)
        ctl('eval','hyprstack_layouts.set_overview(false)')
        print('PASS: moving between special and numbered cards preserves the selected desktop',flush=True)
        action('dock-activate')
        wait(floating,'moved minimized client did not restore to the special workspace')
        if special_open():
            ctl('eval','hl.dispatch(hl.dsp.workspace.toggle_special("music"))')
            wait(lambda:not special_open(),'could not hide the restored special workspace')
        ctl('eval','hyprstack_layouts.set_overview(true)')
        pick(desktop)
        assert not special_open(),'a stale selection followed a window to another desktop'
        assert ctl('repl',f'return hyprstack_layouts.overview_close("{target["address"]}","{target["stableId"]}","WAYLAND-1",{desktop})')=='false'
        ctl('eval','hyprstack_layouts.set_overview(false)')
        print('PASS: a stale overview selection cannot activate or close a moved client',flush=True)
        ctl('reload')
        time.sleep(.5)
        assert not special_open(),'reload reopened a hidden special workspace'
        ctl('eval','hl.dispatch(hl.dsp.workspace.toggle_special("music"))')
        wait(floating,'reload left special windows tiled')
        print('PASS: reload preserves the special workspace and stacking state',flush=True)
        scene,items,wid=special_scene()
        action('minimize')
        other=window(apps[1].pid)
        ctl('eval',f'hyprstack_layouts.action("minimize","{other["address"]}","{other["stableId"]}")')
        wait(lambda:all(window(p.pid)['workspace']['name'].startswith('special:hyprstack-minimized-') for p in apps),
             'both windows did not reach minimized storage')
        if special_open():
            ctl('eval','hl.dispatch(hl.dsp.workspace.toggle_special("music"))')
        wait(lambda:not special_open(),'empty special desktop stayed open')
        assert all(w['minimized'] for w in special_scene()[1])
        pick(wid)
        wait(lambda:special_open() and snapshot()['workspace']==wid,'empty special desktop could not reopen')
        assert all(w['minimized'] for w in special_scene()[1])
        print('PASS: overview can reopen an entirely minimized special desktop',flush=True)
        request={'monitor':'WAYLAND-1','workspace':wid,'argv':['kitty','--class','hics.scratch.launch','sleep','6']}
        assert ctl('repl','return hyprstack_layouts.overview_launch('+json.dumps(json.dumps(request))+')')=='true'
        wait(lambda:any(w["class"]=="hics.scratch.launch" and w["workspace"]["name"]=="special:music"
                        for w in json.loads(ctl('-j','clients'))),'launch missed the special workspace')
        print('PASS: application launch on selected special workspace',flush=True)
        ctl('eval','hyprstack_layouts.set_overview(true)')
        assert ctl('repl',f'return hyprstack_layouts.overview_close("{target["address"]}","{target["stableId"]}","WAYLAND-1",{wid})')=='true'
        wait(lambda:not window(apps[0].pid),'valid close did not reach the minimized client')
        assert window(apps[1].pid)['workspace']['name'].startswith('special:hyprstack-minimized-')
        print('PASS: closing one minimized preview leaves its neighbour hidden',flush=True)
    finally:
        for p in reversed(processes):
            if p.poll() is None:
                p.terminate()
                try:p.wait(timeout=5)
                except subprocess.TimeoutExpired:p.kill();p.wait()
