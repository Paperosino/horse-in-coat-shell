"""Exercise the built-in tour in a temporary profile."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("HICS_TEST_DATA", "/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    (base/"hics").mkdir()
    shell = base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","plugins","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.onboarding
import qs.services
import Hyprstack.Config
ShellRoot {
    FloatingWindow {
        id: host
        implicitWidth: 550; implicitHeight: 480; visible:true
        contentItem.Config.screen:screen?.name??""
        contentItem.Tokens.screen:screen?.name??""
        TourCamera {id:camera; width:parent.width}
    }
    Timer {
        interval:60; running:true; repeat:true
        property int phase:0
        property bool moving:false
        onTriggered: {
            if (!camera.ready) return;
            if (phase===0) {
                camera.travel(1); phase++; return;
            }
            if (phase===1) {
                if (camera.progress<1 && camera.progress>0) moving=true;
                if (!moving || camera.progress<1 || !camera.highlighted) return;
                if(camera.focusY<=0.8 || camera.focusY>=1 || camera.zoom<=1) throw Error("target");
                phase++;
                camera.grabToImage(result=>{
                    result.saveToFile(Quickshell.env("HOME")+"/preview.png");
                    camera.travel(2);
                    PerformancePolicy.locked=true;
                    if (camera.progress!==1 || camera.motion) throw Error("lock");
                    PerformancePolicy.locked=false;
                    GlobalConfig.appearance.reducedMotion=true;
                    camera.travel(0);
                    if (camera.progress!==1 || camera.motion || camera.focusX>=0.25) throw Error("static");
                    console.log("CAMERA_OK"); Qt.quit();
                });
            }
        }
    }
    Timer {interval:5500;running:true;onTriggered:Qt.exit(1)}
}""")
    env = dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,
               XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
               HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
               QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),
               LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result = subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=8)
    output=result.stdout+result.stderr
    assert result.returncode==0 and "CAMERA_OK" in output,output[-2000:]
    assert not any(msg in output for msg in ("TypeError:", "ReferenceError:", "Binding loop")),output[-2000:]
    if os.environ.get("HICS_PREVIEW_OUTPUT"):
        shutil.copy(base/"preview.png",os.environ["HICS_PREVIEW_OUTPUT"])
    print("PASS: camera motion, dock landing, lock and reduced motion")
