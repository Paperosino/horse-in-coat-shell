"""Launcher radio with a local player fixture and isolated session bus."""
import os
import sys
from pathlib import Path
import shutil
import subprocess
import tempfile

if "--private-bus" not in sys.argv:
    # The default session configuration activates desktop portals with the
    # parent session's runtime directory. Only the test MPRIS player is needed.
    with tempfile.TemporaryDirectory(prefix="hics-radio-bus-") as private:
        config=Path(private)/"bus.conf"
        config.write_text('<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen>'
                          '<auth>EXTERNAL</auth><policy context="default"><allow own="*"/>'
                          '<allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>')
        raise SystemExit(subprocess.run(["dbus-run-session","--config-file="+str(config),"--",
            sys.executable,__file__,"--private-bus"],
            env=dict(os.environ,DBUS_SYSTEM_BUS_ADDRESS="unix:path="+private+"/absent")).returncode)

ROOT=Path(__file__).resolve().parents[1]
DATA=Path(os.getenv("HICS_TEST_DATA","/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base=Path(directory)
    mpv=base/"mpv"
    mpv.write_text("""#!/usr/bin/python3
import signal,sys
if 'nashe1.' in sys.argv[-1]: sys.exit(1)
print('HICS_RADIO_READY',flush=True)
signal.pause()
""")
    mpv.chmod(0o755)
    shell=base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","plugins","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.modules.launcher
import qs.components.controls
import qs.services
ShellRoot {
    id: root
    FloatingWindow {
        id:host
        visible:true;implicitWidth:400;implicitHeight:200
        SearchBar {id:field;text:"@Наше"}
        AppList {id:search;search:field;screenState:ShellState.forScreen(host.screen);active:true;width:300;height:120}
    }
    Timer {
        interval:80;running:true;repeat:true
        property int phase:0
        onTriggered:{
            if (!phase && Mpris.players.values.some(p=>p.isPlaying) && search.count===1 && search.requestedState==="actions") {
                search.resultsForText(field.text)[0].onClicked({screenState:{launcher:true}});
                phase=1;
            } else if (phase===1 && Radio.live && Radio.fellBack) {
                if(!Mpris.players.values[0].isPlaying) phase=2;
            } else if (phase===2 && Radio.aside && !Radio.current) {
                Radio.results("@")[0].onClicked({screenState:{launcher:true}});phase=3;
            } else if (phase===3 && Radio.live) {
                const found=Radio.results("@FIP");
                if(found.length!==1 || found[0].name!=="FIP") throw Error("Station hidden by controls");
                found[0].onClicked({screenState:{launcher:true}}); phase=4;
            } else if (phase===4 && Radio.live && Radio.current.name==="FIP") {
                Radio.stop(true);phase=5;
            } else if (phase===5 && Radio.aside && !Radio.current) {
                Radio.results("@")[1].onClicked({screenState:{launcher:true}});
                phase=6;
            } else if (phase===6 && !Radio.current && !Radio.selected) {
                console.log("RADIO_OK");Qt.quit();
            }
        }
    }
    Timer {interval:8500;running:true;onTriggered:Qt.exit(1)}
}""")
    env=dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,XDG_DATA_HOME=directory,
        XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
        HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),QML_IMPORT_PATH=str(DATA/"qml"),
        QML2_IMPORT_PATH=str(DATA/"qml"),LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    env.update(PATH=directory+":"+env["PATH"])
    mock=subprocess.Popen([sys.executable,ROOT/"tests/mock_radio_player.py"],stdout=subprocess.PIPE,text=True)
    try:
        assert mock.stdout.readline().strip()=="ready"
        result=subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=12)
    finally:
        mock.terminate()
        mock.wait(timeout=3)
    output=result.stdout+result.stderr
    if result.returncode or any(e in output for e in ["Binding loop","ReferenceError","TypeError"]):print(output)
    assert result.returncode==0 and "RADIO_OK" in output and not any(e in output for e in ["Binding loop","ReferenceError","TypeError"]),output[-1800:]
    print("PASS: radio query, fallback, aside, resume, switch and stop")
