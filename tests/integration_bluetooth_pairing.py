#!/usr/bin/env python3
"""Exercise the pairing state machine against isolated BlueZ and session buses."""
import os, subprocess, sys, tempfile
from pathlib import Path
from integration_support import snapshot_qml_runtime
ROOT=Path(__file__).resolve().parents[1]
QS='/usr/share/hics/qs/bin/hics-qs'
MOCK=r'''
import dbus, dbus.service, dbus.mainloop.glib, os
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus=dbus.bus.BusConnection(os.environ['DBUS_SYSTEM_BUS_ADDRESS'])
names=[dbus.service.BusName(name,bus) for name in (('org.bluez',) if os.environ['SCENARIO']=='agent-error' else ('org.bluez','org.blueman.Applet'))]
trace=os.environ['TRACE'];scenario=os.environ['SCENARIO']
def record(value):
 with open(trace,'a') as f:f.write(value+'\n')
class Failure(dbus.DBusException):
 _dbus_error_name='org.bluez.Error.Failed'
class AlreadyPaired(dbus.DBusException):
 _dbus_error_name='org.bluez.Error.AlreadyExists'
class Device(dbus.service.Object):
 def __init__(self):super().__init__(bus,'/org/bluez/hci0/dev_11_22_33_44_55_66')
 @dbus.service.method('org.bluez.Device1',in_signature='',out_signature='',async_callbacks=('ok','error'))
 def Pair(self,ok,error):
  record('pair')
  if scenario=='pair-error':error(Failure('test authentication failure'))
  elif scenario=='already-paired':error(AlreadyPaired('already paired'))
  elif scenario=='cancel':GLib.timeout_add(700,lambda:(ok(),False)[1])
  else:ok()
 @dbus.service.method('org.bluez.Device1',in_signature='',out_signature='')
 def CancelPairing(self):record('cancel')
 @dbus.service.method('org.bluez.Device1',in_signature='',out_signature='')
 def Connect(self):
  record('connect')
  if scenario=='connect-error':raise Failure('host is down')
 @dbus.service.method('org.bluez.Device1',in_signature='',out_signature='')
 def Disconnect(self):record('disconnect')
 @dbus.service.method('org.freedesktop.DBus.Properties',in_signature='ssv',out_signature='')
 def Set(self,interface,name,value):
  assert interface=='org.bluez.Device1' and name=='Trusted' and value
  record('trust')
Device();print('ready',flush=True);GLib.MainLoop().run()
'''
QML='''import QtQuick
import Quickshell
import Hyprstack.Services
ShellRoot {
 BluetoothPairing { id: op
  Component.onCompleted: op.start("/org/bluez/hci0/dev_11_22_33_44_55_66")
  onChanged: {
   if (op.phase === "connected" || op.phase === "error") { console.log("RESULT",op.phase,op.errorPhase,op.error); Qt.quit(); }
   if (op.phase === "pairing" && "__CASE__" === "cancel") cancelTimer.start();
  }
 }
 Timer { id: cancelTimer; interval: 100; onTriggered: { op.cancel(); finishTimer.start(); } }
 Timer { id: finishTimer; interval: 1100; onTriggered: { console.log("RESULT",op.phase,op.error); Qt.quit(); } }
 Timer { interval: 10000; running:true; onTriggered: { console.error("TIMEOUT"); Qt.exit(7); } }
}
'''
with tempfile.TemporaryDirectory(prefix='hics-bluetooth-test-') as name:
 base=Path(name)
 for case in ('success','already-paired','agent-error','pair-error','connect-error','cancel'):
  shell=base/case;shell.mkdir();(shell/'shell.qml').write_text(QML.replace('__CASE__',case))
  services=shell/'services';services.mkdir()
  if case!='agent-error':(services/'org.blueman.Applet.service').write_text('[D-BUS Service]\nName=org.blueman.Applet\nExec=/usr/bin/false\n')
  config=shell/'bus.conf';config.write_text('<busconfig><type>session</type><listen>unix:tmpdir='+str(shell)+'</listen><auth>EXTERNAL</auth><servicedir>'+str(services)+'</servicedir><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
  bus=subprocess.Popen(['dbus-daemon','--config-file='+str(config),'--nofork','--print-address=1'],stdout=subprocess.PIPE,text=True)
  try:
   address=bus.stdout.readline().strip();assert address
   trace=shell/'trace';env=dict(os.environ,DBUS_SESSION_BUS_ADDRESS=address,DBUS_SYSTEM_BUS_ADDRESS=address,TRACE=str(trace),SCENARIO=case,QT_QPA_PLATFORM='offscreen')
   mock=subprocess.Popen([sys.executable,'-c',MOCK],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
   try:
    assert mock.stdout.readline().strip()=='ready',mock.stderr.read()
    snap=base/(case+'-runtime');snap.mkdir();env.update(snapshot_qml_runtime(ROOT,snap))
    result=subprocess.run([QS,'-p',str(shell)],env=env,capture_output=True,text=True,timeout=15)
    output=result.stdout+result.stderr;events=trace.read_text().splitlines() if trace.exists() else []
    expected={'success':['pair','trust','connect'],'already-paired':['pair','trust','connect'],'agent-error':[],'pair-error':['pair'],'connect-error':['pair','trust','connect'],'cancel':['pair','cancel']}[case]
    assert result.returncode==0,(case,output)
    assert events==expected,(case,events,output)
    assert ('RESULT connected' if case in ('success','already-paired') else 'RESULT cancelled' if case=='cancel' else 'RESULT error') in output,(case,output)
    if case=='pair-error':assert 'test authentication failure' in output,output
    if case=='agent-error':assert 'RESULT error agent' in output,output
    if case=='pair-error':assert 'RESULT error pairing' in output,output
    if case=='connect-error':assert 'host is down' in output,output
    if case=='connect-error':assert 'RESULT error connecting' in output,output
    print('PASS:',case,events,flush=True)
   finally:
    mock.terminate();mock.wait(timeout=5)
  finally:
   bus.terminate();bus.wait(timeout=5)
