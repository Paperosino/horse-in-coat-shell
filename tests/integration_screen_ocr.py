#!/usr/bin/env python3
"""Run with dbus-run-session -- python3 tests/integration_screen_ocr.py.
Only the nested compositor owns the test clipboard.
"""
from pathlib import Path
import os,subprocess as sp,tempfile,shutil,time,json
from integration_support import require_wayland_session

require_wayland_session()
root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="ocr-fixture-") as tmp:
 d=Path(tmp)
 env=dict(os.environ,HOME=tmp,HICS_NO_ONBOARDING='1',XDG_RUNTIME_DIR=tmp,XDG_CONFIG_HOME=tmp,XDG_DATA_HOME=tmp,XDG_CACHE_HOME=tmp,XDG_STATE_HOME=tmp,AQ_BACKEND='wayland',WAYLAND_DISPLAY=os.path.join(os.environ['XDG_RUNTIME_DIR'],os.environ['WAYLAND_DISPLAY']),HYPRSTACK_DATA_DIR='/usr/share/hics')
 env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
 sp.run(['zint','-b','58','--scale=2','--quietzones','-d','https://example.invalid/qr','-o',d/'qr.png'],check=True)
 opener=d/'xdg-open'
 opener.write_text('#!/bin/sh\nprintf "%s" "$1" > "$HOME/opened"\n')
 opener.chmod(0o755)
 env['PATH']=str(d)+':'+env['PATH']
 cfg=d/'test.lua'
 rule=next(line for line in (root/"shell/assets/hyprland/layouts.lua").read_text().splitlines() if "hyprstack-area-picker" in line and "no_screen_share" in line)
 cfg.write_text(rule+"\nhl.config({animations={enabled=false}})\n"+'hl.monitor({output="WAYLAND-1",mode="1280x720@60",position="0x0",scale=1})\n')
 shell=d/'shell'
 shutil.copytree('/usr/share/hics/shell',shell,symlinks=True)
 for file in ['assets/ocr.py','modules/areapicker/AreaPicker.qml','modules/areapicker/PickerSession.qml','modules/areapicker/Picker.qml','modules/areapicker/RopeFrame.qml','services/Overview.qml','services/OverviewLayout.js','services/Hypr.qml','modules/bar/components/workspaces/Workspaces.qml','modules/bar/components/workspaces/Workspace.qml']:
  shutil.copy(root/'shell'/file,shell/file)
 area=shell/'modules/areapicker/AreaPicker.qml'
 area.write_text(area.read_text().replace('Recorder.start(args);','console.error("Unexpected recording start");'))
 picker=shell/'modules/areapicker/Picker.qml'
 source=picker.read_text().replace('Choice { icon: "search"; text: Tr.tr("Search text")','Choice { id:searchButton; icon: "search"; text: Tr.tr("Search text")')
 source=source.replace('icon: "cloud_upload"; text: Tr.tr("Send to Lens")','id:uploadButton; icon: "cloud_upload"; text: Tr.tr("Send to Lens")')
 helper=shell/'assets/ocr.py'
 helper.write_text(helper.read_text().replace('page = lens_form(path)', 'page = lens_form(path); (Path.home()/"fixture.html").write_bytes(page); return 0'))
 picker.write_text(source.replace("    focus: true", """    IpcHandler {
        target:"fixture"
        function region():string {return root.recordingBox()}
        function limits():bool {
            root.adjustBox(-100000,-100000,true)
            if (root.sw!==4 || root.sh!==4) return false
            root.adjustBox(100000,100000,false)
            if (root.rsx+root.sw!==root.width || root.rsy+root.sh!==root.height) return false
            root.adjustBox(-100000,-100000,false)
            root.adjustBox(100000,100000,true)
            return root.rsx===0 && root.rsy===0 && root.sw===root.width && root.sh===root.height
        }
        function audio():bool {return root.loader.sound}
        function cancel():void {closeAnim.start()}
        function captured():bool {return root.frameReady && root.opacity>0.95}
        function marked():bool {return root.pressed && root.sw>100 && root.sh>100}
        function button():string {
            if (!root.choosing || !searchButton.visible) return "";
            const p=searchButton.mapToItem(root,searchButton.width/2,searchButton.height/2);
            return Math.round(p.x*1280/root.width)+" "+Math.round(p.y*720/root.height);
        }
        function upload():string {
            if (!root.choosing || !uploadButton.visible) return "";
            const p=uploadButton.mapToItem(root,uploadButton.width/2,uploadButton.height/2);
            return Math.round(p.x*1280/root.width)+" "+Math.round(p.y*720/root.height);
        }
    }
    focus: true"""))
 (shell/'shell.qml').rename(shell/'Desktop.qml')
 (shell/'shell.qml').write_text('''import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.modules.areapicker
ShellRoot {
    AreaPicker {}
    Component.onCompleted: {
        const c=Qt.createComponent(Qt.resolvedUrl("Desktop.qml"));
        if (c.status!==Component.Ready) console.error(c.errorString());
    }
    PanelWindow {
        anchors { top:true;bottom:true;left:true;right:true }
        WlrLayershell.layer: WlrLayer.Background
        color:"white"
        Image { x:36;y:36;source:"file://"+Quickshell.env("HOME")+"/qr.png" }
        Text { anchors.centerIn:parent; font.pixelSize:48;color:"black";text:"Привет Linux 123" }
    }
}''')
 for flag,name in [('client-header','virtual-pointer.h'),('private-code','virtual-pointer-protocol.c')]:
  sp.run(['wayland-scanner',flag,root/'tests/fixtures/wlr-virtual-pointer-unstable-v1.xml',d/name],check=True)
 sp.run(['cc',root/'tests/fixtures/virtual-pointer.c',d/'virtual-pointer-protocol.c','-I',d,'-lwayland-client','-o',d/'pointer'],check=True)
 for flag,name in [('client-header','virtual-keyboard.h'),('private-code','virtual-keyboard-protocol.c')]:
  sp.run(['wayland-scanner',flag,root/'tests/fixtures/virtual-keyboard.xml',d/name],check=True)
 sp.run(['cc',root/'tests/fixtures/virtual-keyboard-stream.c',d/'virtual-keyboard-protocol.c','-I',d,'-lwayland-client','-lxkbcommon','-o',d/'keyboard'],check=True)
 def wait(fn):
  end=time.monotonic()+9
  while time.monotonic()<end:
   result=fn()
   if result:return result
   time.sleep(.1)
  raise RuntimeError('Timeout')
 procs=[]
 try:
  hyp=sp.Popen(['Hyprland','--config',cfg],env=env,stdout=sp.DEVNULL,stderr=sp.DEVNULL)
  procs.append(hyp)
  sock=wait(lambda:next((x for x in d.glob("wayland-*") if x.is_socket()),None))
  env.update(WAYLAND_DISPLAY=sock.name,HYPRLAND_INSTANCE_SIGNATURE=wait(lambda:next((x.name for x in (d/'hypr').glob('*') if x.is_dir()),None)))
  qenv=dict(env,LD_LIBRARY_PATH='/usr/share/hics/qs/lib',QML2_IMPORT_PATH='/usr/share/hics/qml',QML_IMPORT_PATH='/usr/share/hics/qml',HYPRSTACK_SHELL_DIR=str(shell))
  qs='/usr/share/hics/qs/bin/hics-qs'
  q=sp.Popen([qs,'-p',shell],env=qenv)
  procs.append(q)
  wait(lambda:sp.run([qs,'ipc','-p',shell,'call','picker','ocr'],env=qenv,capture_output=True).returncode==0)
  def ready():
   raw=sp.check_output(['hyprctl','-j','layers'],env=env,text=True)
   return 'area-picker' in raw
  def fixture(method):
   return sp.run([qs,'ipc','-p',shell,'call','fixture',method],env=qenv,capture_output=True,text=True,timeout=2).stdout.strip()
  wait(lambda:ready() and fixture("captured")=="true")
  sp.run([d/'pointer'],env=env,input='move 248 260\nbutton 272 1\nmove 1050 450\nbutton 272 0\n',text=True,check=True,timeout=3)
  def paste():
   return sp.run(['wl-paste','-n'],env=env,timeout=2,capture_output=True,text=True).stdout.strip()
  text=wait(paste)
  print('OCR:',text)
  assert text.splitlines()[0]=='Привет Linux 123' and wait(lambda:not list(d.glob('hics-ocr-*.png')))
  def select(action,points):
   wait(lambda:not ready())
   sp.run([qs,'ipc','-p',shell,'call','picker',action],env=qenv,check=True,timeout=3)
   wait(lambda:ready() and fixture("captured")=="true")
   with sp.Popen([d/'pointer'],env=env,stdin=sp.PIPE,stdout=sp.PIPE,text=True) as pointer:
    assert pointer.stdout.readline().strip()=='ready'
    for i,command in enumerate(points.splitlines()):
     pointer.stdin.write(command+'\n')
     pointer.stdin.flush()
     assert pointer.stdout.readline().strip()=='ok'
     if action=="search" and i==3:wait(lambda:fixture("marked")=="true")
    pointer.stdin.close()
    pointer.wait(timeout=3)
  select("qr","move 20 20\nbutton 272 1\nmove 234 223\nbutton 272 0\n")
  wait(lambda:paste()=="https://example.invalid/qr")
  assert not (d/"opened").exists()
  select("search","move 248 260\nbutton 272 1\nmove 1050 260\nmove 1050 450\nmove 248 450\nmove 248 260\nbutton 272 0\n")
  pos=wait(lambda:sp.run([qs,"ipc","-p",shell,"call","fixture","upload"],env=qenv,capture_output=True,text=True,timeout=2).stdout.strip())
  sp.run([d/'pointer'],env=env,input=f"move {pos}\nbutton 272 1\nbutton 272 0\n",text=True,check=True,timeout=3)
  import base64, re, io
  from PIL import Image
  wait(lambda:(d/"fixture.html").exists())
  data=base64.b64decode(re.search(r'atob\("([^"]+)',(d/"fixture.html").read_text())[1])
  frame=Image.open(io.BytesIO(data)).convert("L")
  low,high=frame.getextrema()
  assert low<80 and high>200 and frame.width>300, (frame.size,low,high)
  select("search","move 248 260\nbutton 272 1\nmove 1050 260\nmove 1050 450\nmove 248 450\nmove 248 260\nbutton 272 0\n")
  pos=wait(lambda:sp.run([qs,"ipc","-p",shell,"call","fixture","button"],env=qenv,capture_output=True,text=True,timeout=2).stdout.strip())
  sp.run([d/'pointer'],env=env,input=f"move {pos}\nbutton 272 1\nbutton 272 0\n",text=True,check=True,timeout=3)
  from urllib.parse import unquote
  wait(lambda:(d/"opened").exists())
  assert unquote((d/"opened").read_text()).splitlines()[0]=="https://www.google.com/search?q=Привет Linux 123"
  wait(lambda:not list(d.glob('hics-ocr-*.png')))
  (d/"opened").unlink()
  image=d/"hics-ocr-lens.png"
  shutil.copy(d/"qr.png",image)
  sp.run(["python3",shell/"assets/ocr.py",image,"lens"],env=env,timeout=10,check=True)
  assert (d/"opened").read_text()=="https://lens.google.com/" and not image.exists()
  assert sp.check_output(["wl-paste","-n","--type","image/png"],env=env,timeout=3)==(d/"qr.png").read_bytes()
  select("openClip","move 248 260\nbutton 272 1\nmove 1050 450\nbutton 272 0\n")
  from PIL import Image
  import io
  def captured_region():
   data=sp.run(["wl-paste","-n","--type","image/png"],capture_output=True,env=env,timeout=2).stdout
   if not data or data==(d/"qr.png").read_bytes():return False
   selection=Image.open(io.BytesIO(data)).convert("L")
   return selection.width>300 and selection.getextrema()[1]>220
  wait(captured_region)
  assert not list(d.glob("hics-freeze-*.png"))
  keyboard=sp.Popen([d/'keyboard'],env=env,stdin=sp.PIPE,stdout=sp.PIPE,text=True)
  procs.append(keyboard)
  assert keyboard.stdout.readline().strip()=='ready'
  def key(code,mods=0):
   for line in (f'modifiers {mods}',f'key {code} 1',f'key {code} 0','modifiers 0'):
    keyboard.stdin.write(line+'\n');keyboard.stdin.flush()
    assert keyboard.stdout.readline().strip()=='ok'
  for action in ("recordArea", "recordAreaAudio"):
   start,end=("248 260","824 450") if action=="recordArea" else ("824 450","248 260")
   select(action, f"move {start}\nbutton 272 1\nmove {end}\nbutton 272 0\n")
   box=wait(lambda:fixture("region"))
   assert fixture("audio")==("true" if action=="recordAreaAudio" else "false")
   with sp.Popen([d/'pointer'],env=env,stdin=sp.PIPE,stdout=sp.PIPE,text=True) as pointer:
    assert pointer.stdout.readline().strip()=='ready'
    def point(line):
     pointer.stdin.write(line+'\n');pointer.stdin.flush()
     assert pointer.stdout.readline().strip()=='ok'
    point('move 330 352')
    point('button 272 1')
    wait(lambda:fixture("marked")=="true")
    key(28) # Enter cannot commit a drag in progress.
    point('move 380 382')
    point('button 272 0')
    pointer.stdin.close()
    pointer.wait(timeout=3)
   moved=wait(lambda:(value:=fixture("region")) and value!=box and value)
   assert moved.split()[1]==box.split()[1],(box,moved)
   origin,size=moved.split()
   w,h=map(int,size.split('x'))
   key(106,4) # Ctrl+Right
   wait(lambda:fixture("region")==f"{origin} {w+1}x{h}")
   key(103,5) # Ctrl+Shift+Up
   wait(lambda:fixture("region")==f"{origin} {w+1}x{h-10}")
   x,y=map(int,origin.split(','))
   key(105,1) # Shift+Left
   wait(lambda:fixture("region")==f"{x-10},{y} {w+1}x{h-10}")
   assert fixture('limits')=='true'
   key(1)
   wait(lambda:not ready())
  print("PASS: forward and reverse recording boxes, Enter during drag, audio, Ctrl resize, Shift step and Escape")
  print("PASS: QR copy, confirmed freehand text search and Lens clipboard with mock browser")
 finally:
  for p in reversed(procs):
   p.terminate()
   try:p.wait(3)
   except sp.TimeoutExpired:p.kill();p.wait()
