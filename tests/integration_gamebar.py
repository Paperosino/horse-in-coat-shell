#!/usr/bin/env python3
"""Verify game cards with a fullscreen Qt client on Hyprland 0.57.2 in a nested session.

Usage: integration_gamebar.py /path/to/extracted/root
Set HICS_TEST_RECORD_AUDIO=1 to verify system audio via an isolated PipeWire sink.
Use matching Hyprland executables and libraries on PATH/LD_LIBRARY_PATH.
The session and system buses, user files and audio are isolated.
"""
import json,os,subprocess,tempfile,time,sys
from pathlib import Path
if len(sys.argv)!=2:raise SystemExit(__doc__)
root=Path(sys.argv[1]).resolve(strict=True);data=root/'usr/share/hics'
sys.path.insert(0,str(data/'shell/assets'))
import session_bootstrap
with tempfile.TemporaryDirectory(prefix='hics-packaged-session-') as name:
 b=Path(name);(b/'home').mkdir(); config=b/'config'; variables,entry=session_bootstrap.prepare(data,config)
 env=dict(os.environ,**variables,HOME=str(b/'home'),AQ_BACKEND='wayland',XDG_CONFIG_HOME=str(config),XDG_DATA_HOME=str(b/'data'),XDG_STATE_HOME=str(b/'state'),XDG_CACHE_HOME=str(b/'cache'),HYPRSTACK_NESTED='1',HICS_NO_ONBOARDING='1',HICS_CONFIG_NO_SYSTEMD='1',HICS_DISPLAY_NO_SYSTEMD='1',DBUS_SYSTEM_BUS_ADDRESS='unix:path='+str(b/'absent-system'),PULSE_SERVER='unix:'+str(b/'absent-pulse'),PIPEWIRE_REMOTE='hics-fixture-absent',HICS_HELPER_DIR=str(root/'usr/bin'),HICS_SHELL_DIR=str(data/'shell'),HYPRSTACK_SHELL_DIR=str(data/'shell'),HICS_LIB_DIR=str(data/'lib'),QT_QPA_PLATFORM='wayland')
 env.pop('HYPRLAND_INSTANCE_SIGNATURE',None)
 processes=[]
 try:
  busconfig=b/'bus.conf';busconfig.write_text('<busconfig><type>session</type><listen>unix:path='+str(b/'bus')+'</listen><auth>EXTERNAL</auth><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
  bus=subprocess.Popen(['dbus-daemon','--nofork','--print-address=1','--config-file='+str(busconfig)],stdout=subprocess.PIPE,text=True);processes.append(bus);env['DBUS_SESSION_BUS_ADDRESS']=bus.stdout.readline().strip()
  audio_test=os.environ.get("HICS_TEST_RECORD_AUDIO")=="1"
  if audio_test:
   # Keep both the server socket and playback entirely inside the fixture.
   audio_dir=b/"audio"
   audio_dir.mkdir(mode=0o700)
   env.update(PIPEWIRE_RUNTIME_DIR=str(audio_dir),PIPEWIRE_REMOTE="pipewire-0",
              PULSE_RUNTIME_PATH=str(audio_dir),PULSE_SERVER="unix:"+str(audio_dir/"native"))
   def audio_process(*args):
    with (b/"audio.log").open("a") as log:
     processes.append(subprocess.Popen(args,env=env,stdout=log,stderr=log))
   def audio_wait(condition):
    deadline=time.monotonic()+6
    while not condition():
     assert time.monotonic()<deadline,(b/"audio.log").read_text()[-1500:]
     time.sleep(.05)
   audio_process("pipewire")
   audio_wait(lambda:(audio_dir/"pipewire-0").is_socket())
   audio_process("wireplumber","-p","policy")
   audio_process("pipewire-pulse")
   audio_wait(lambda:(audio_dir/"native").is_socket())
   def pactl(*args):
    return subprocess.check_output(["pactl",*args],env=env,text=True,timeout=3).strip()
   pactl("load-module","module-null-sink","sink_name=hics_test")
   audio_wait(lambda:"hics_test.monitor" in pactl("list","short","sources"))
   pactl("set-default-sink","hics_test")
   audio_wait(lambda:pactl("get-default-sink")=="hics_test")
  with (b/'compositor.log').open('w') as log:comp=subprocess.Popen(['Hyprland','--config',str(entry)],env=env,stdout=log,stderr=subprocess.STDOUT);processes.append(comp)
  for _ in range(120):
   if comp.poll() is not None:raise RuntimeError('compositor exited')
   inst=next((x for x in json.loads(subprocess.check_output(['hyprctl','instances','-j'])) if x['pid']==comp.pid),None)
   if inst:break
   time.sleep(.1)
  else:raise RuntimeError('no compositor')
  env.update(WAYLAND_DISPLAY=inst['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=inst['instance'])
  def ctl(*args):
   return subprocess.check_output(["hyprctl","-i",inst["instance"],*args],env=env,text=True,timeout=8).strip()
  import shutil
  src=Path(__file__).resolve().parents[1]
  env.update(HYPRSTACK_RECORDINGS_DIR=str(b/"recordings"),PATH=str(root/"usr/bin")+":"+env["PATH"])
  shell=b/"shell"
  shutil.copytree(src/"shell",shell,ignore=shutil.ignore_patterns("plugin","extras","__pycache__"))
  for flag,name in [("client-header","virtual-pointer.h"),("private-code","virtual-pointer-protocol.c")]:
   subprocess.run(["wayland-scanner",flag,src/"tests/fixtures/wlr-virtual-pointer-unstable-v1.xml",b/name],check=True)
  subprocess.run(["cc",src/"tests/fixtures/virtual-pointer.c",b/"virtual-pointer-protocol.c","-I",b,"-lwayland-client","-o",b/"pointer"],check=True)
  (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.gamebar
import Quickshell.Io
import qs.services
ShellRoot {
 GameBar {id:bar;blocked:false;selecting:false}
 IpcHandler {
    target:"captureTest"
    function start():void {bar.capture("record","")}
    function region():void {Recorder.start(["-r","20,30 320x180"])}
    function withSound():void {Recorder.start(["-r","20,30 320x180","-s"])}
    function status():string {return Recorder.commandError || Recorder.lastError || Recorder.state}
    function stop():void {Recorder.stop()}
 }
}
""")
  view=shell/"modules/gamebar/GameWindow.qml"
  view.write_text("import Quickshell.Io\n"+view.read_text().replace("pragma ComponentBehavior: Bound","").replace("    name:", """    IpcHandler {
      target:"probe"
      function openAll():void {root.expanded=[0,1,2,3,4,5,6,7];}
      function pin():void {root.expanded=[1];root.pin(1);}
      function info():string {
        const data=[];
        for(let i=0;i<panels.count;++i){
          const panel=panels.itemAt(i);
          if(panel.active) data.push([i,panel.x,panel.y,panel.width,panel.height]);
        }
        return JSON.stringify({data,w:root.width,h:root.height,interactive:root.interactive});
      }
    }
    name:""",1))
  view.write_text("pragma ComponentBehavior: Bound\n"+view.read_text())
  def wait(fn):
   end=time.monotonic()+9
   while time.monotonic()<end:
    if fn():return
    time.sleep(.08)
   raise AssertionError("timeout")
  win=subprocess.Popen(["python3","-c", """from PySide6.QtWidgets import QApplication,QWidget
from pathlib import Path
app=QApplication([])
app.setDesktopFileName("org.test.hics")
class Test(QWidget):
 def mousePressEvent(self,event):Path.home().joinpath("clicked").touch()
w=Test()
w.showFullScreen()
app.exec()"""],env=env)
  processes.append(win)
  def focused():return json.loads(ctl("-j","activewindow")).get("class")=="org.test.hics"
  wait(focused)
  qenv=dict(env,HYPRSTACK_SHELL_DIR=str(shell),LD_LIBRARY_PATH=str(data/"qs/lib"),
            QML2_IMPORT_PATH=str(data/"qml"),QML_IMPORT_PATH=str(data/"qml"))
  qs=data/"qs/bin/hics-qs"
  with (b/"overlay.log").open("w") as log:
   overlay=subprocess.Popen([qs,"-p",shell],env=qenv,stdout=log,stderr=subprocess.STDOUT)
  processes.append(overlay)
  def ipc(target,fn):
   return subprocess.run([qs,"ipc","-p",shell,"call",target,fn],env=qenv,capture_output=True,text=True,timeout=3)
  def layer():return "hyprstack-game-bar" in ctl("-j","layers")
  wait(lambda:ipc("gameBar","visible").returncode==0)
  assert not layer()
  ipc("gameBar","toggle")
  wait(layer)
  wait(lambda:ipc("probe","openAll").returncode==0)
  def info():return json.loads(ipc("probe","info").stdout)
  wait(lambda:len(info()["data"])==8)
  print(info(),flush=True)
  assert focused()
  ipc("probe","pin")
  ipc("gameBar","toggle")
  wait(lambda:not info()["interactive"])
  result=info()
  assert len(result["data"])==1 and focused(),result
  _,x,y,w,h=result["data"][0]
  pointer=dict(env,HYPRSTACK_POINTER_WIDTH=str(result["w"]),HYPRSTACK_POINTER_HEIGHT=str(result["h"]))
  subprocess.run([b/"pointer"],input=f"move {int(x+w/2)} {int(y+h/2)}\nbutton 272 1\nbutton 272 0\n",env=pointer,text=True,timeout=4,check=True)
  wait(lambda:(b/"home/clicked").exists())
  ipc("gameBar","toggle")
  ipc("probe","pin")
  ipc("gameBar","toggle")
  wait(lambda:not layer())
  # The nested monitor contains only this fixture. Never record host output.
  assert env["WAYLAND_DISPLAY"]==inst["wl_socket"] and env["WAYLAND_DISPLAY"]!=os.environ["WAYLAND_DISPLAY"]
  def recording():return ipc("captureTest","status").stdout.strip()
  ipc("captureTest","start").check_returncode()
  try:
   wait(lambda:recording()=="recording")
   wait(lambda:any((b/"recordings").glob("*.mp4")))
   assert not layer()
   def record_cli(*args):
    return subprocess.check_output([root/"usr/bin/hics","record",*args],env=env,text=True,timeout=5)
   pid=json.loads(record_cli("--status"))["pid"]
   assert Path(f"/proc/{pid}/comm").read_text().strip()=="wf-recorder"
   assert Path(f"/proc/{pid}/root/tmp").stat().st_dev!=Path("/tmp").stat().st_dev
   record_cli("--pause")
   wait(lambda:Path(f"/proc/{pid}/stat").read_text().split()[2]=="T")
   record_cli("--start")
   unchanged=json.loads(record_cli("--status"))
   assert unchanged["pid"]==pid and unchanged["paused"],unchanged
   record_cli("--pause")
   wait(lambda:Path(f"/proc/{pid}/stat").read_text().split()[2]!="T")
   print("PASS: private capture buffers, pause and resume")
   # Trigger visible changes in the isolated client for damage-based capture.
   ctl("dispatch","hl.dsp.window.fullscreen({mode='fullscreen'})")
   wait(lambda:not focused() or not json.loads(ctl("-j","activewindow")).get("fullscreen"))
  finally:
   ipc("captureTest","stop")
   wait(lambda:recording()=="idle")
  video=next((b/"recordings").glob("*.mp4"))
  size=subprocess.check_output(["ffprobe","-v","error","-select_streams","v:0","-show_entries","stream=width,height","-of","json",video],text=True,timeout=6)
  stream=json.loads(size)["streams"][0]
  assert stream["width"]>0 and stream["height"]>0
  print("PASS: Game Bar recording and finalized video",stream)
  # Explicit coordinates should start directly, without invoking slurp.
  output=json.loads(ctl("-j","monitors"))[0]
  if audio_test:
   assert not subprocess.check_output(["ffprobe","-v","error","-select_streams","a","-show_entries","stream=index","-of","csv=p=0",video],timeout=5)
   audio_process("ffmpeg","-v","error","-re","-f","lavfi","-i","sine=frequency=997:duration=20","-f","pulse","-device","hics_test","fixture")
   audio_wait(lambda:bool(pactl("list","short","sink-inputs")))
  ipc("captureTest","withSound" if audio_test else "region").check_returncode()
  try:
   wait(lambda:recording()=="recording")
   region=Path(json.loads(record_cli("--status"))["path"])
   assert region!=video and region.parent==b/"recordings"
   ctl("dispatch","hl.dsp.window.fullscreen({mode='fullscreen'})")
   if audio_test:
    audio_wait(lambda:bool(pactl("list","short","source-outputs")))
    time.sleep(1)  # Collect enough samples to distinguish the test tone from silence.
   wait(focused)
  finally:
   ipc("captureTest","stop").check_returncode()
   wait(lambda:recording()=="idle")
  dimensions=subprocess.check_output(["ffprobe","-v","error","-select_streams","v:0","-show_entries","stream=width,height","-of","json",region],text=True,timeout=6)
  frame=json.loads(dimensions)["streams"][0]
  assert (frame["width"],frame["height"])==tuple(round(n*output["scale"]) for n in (320,180)),(frame,output["scale"])
  print("PASS: explicit recording region at output scale",frame)
  if audio_test:
   import array,cmath
   samples=array.array("h",subprocess.check_output(["ffmpeg","-v","error","-i",region,"-map","0:a:0","-ac","1","-ar","8000","-f","s16le","-"],timeout=8))
   basis=[cmath.exp(-2j*cmath.pi*997*i/8000) for i in range(2000)]
   peaks=[abs(sum(x*y for x,y in zip(samples[j:j+2000],basis)))/1000
          for j in range(0,len(samples)-1999,2000)]
   assert len(samples)>3000 and max(peaks)>500,(len(samples),peaks)
   print("PASS: system audio present only when requested",len(samples),max(samples))
  issues=[line for line in (b/"overlay.log").read_text().splitlines() if "gamebar/" in line]
  assert not issues,issues[:15]
  print("PASS: overlay lifecycle, eight cards, focus and click-through pinned surface")
 finally:
  print((b/"overlay.log").read_text()[-3000:] if (b/"overlay.log").exists() else "")
  for p in reversed(processes):
   if p.poll() is None:p.terminate()
  for p in reversed(processes):
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:p.kill();p.wait()
