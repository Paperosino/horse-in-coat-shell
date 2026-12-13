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
 env=dict(os.environ,HOME=tmp,XDG_RUNTIME_DIR=tmp,XDG_CONFIG_HOME=tmp,XDG_DATA_HOME=tmp,XDG_CACHE_HOME=tmp,XDG_STATE_HOME=tmp,AQ_BACKEND='wayland',WAYLAND_DISPLAY=os.path.join(os.environ['XDG_RUNTIME_DIR'],os.environ['WAYLAND_DISPLAY']),HYPRSTACK_DATA_DIR='/usr/share/hics')
 env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
 cfg=d/'test.lua'
 cfg.write_text('hl.monitor({output="WAYLAND-1",mode="1280x720@60",position="0x0",scale=1})\n')
 shell=d/'shell'
 shutil.copytree('/usr/share/hics/shell',shell,symlinks=True)
 for file in ['assets/ocr.py','modules/areapicker/AreaPicker.qml','modules/areapicker/Picker.qml','services/Overview.qml','services/OverviewLayout.js','services/Hypr.qml','modules/bar/components/workspaces/Workspaces.qml','modules/bar/components/workspaces/Workspace.qml']:
  shutil.copy(root/'shell'/file,shell/file)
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
        Text { anchors.centerIn:parent; font.pixelSize:48;color:"black";text:"Привет Linux 123" }
    }
}''')
 for flag,name in [('client-header','virtual-pointer.h'),('private-code','virtual-pointer-protocol.c')]:
  sp.run(['wayland-scanner',flag,root/'tests/fixtures/wlr-virtual-pointer-unstable-v1.xml',d/name],check=True)
 sp.run(['cc',root/'tests/fixtures/virtual-pointer.c',d/'virtual-pointer-protocol.c','-I',d,'-lwayland-client','-o',d/'pointer'],check=True)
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
  wait(ready)
  sp.run([d/'pointer'],env=env,input='move 248 260\nbutton 272 1\nmove 1050 450\nbutton 272 0\n',text=True,check=True,timeout=3)
  def paste():
   return sp.run(['wl-paste','-n'],env=env,timeout=2,capture_output=True,text=True).stdout.strip()
  text=wait(paste)
  print('OCR:',text)
  assert text=='Привет Linux 123' and not list(d.glob('hics-ocr-*.png'))
 finally:
  for p in reversed(procs):
   p.terminate()
   try:p.wait(3)
   except sp.TimeoutExpired:p.kill();p.wait()
