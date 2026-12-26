"""Exercise the built-in tour in a temporary profile."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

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
    // Instantiate the real wizard sections without mapping a fullscreen
    // surface or starting the user's session shortcut guard.
    Wizard { id:wizard; model:Quickshell.screens }
    FloatingWindow {
        id: host
        implicitWidth: 550; implicitHeight: 480; visible:true
        contentItem.Config.screen:screen?.name??""
        contentItem.Tokens.screen:screen?.name??""
        TourCamera {id:camera; width:parent.width}
        ActionDemo {id:demo; width:parent.width; visible:false}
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
                    Onboarding.step=8;
                    camera.visible=false;
                    demo.visible=true;
                    Keybinds.bindings=[{action:"Open launcher",shortcuts:["Super + Space"]}];
                    for (let i=0;i<demo.scenes.length;i++) {
                        demo.play(i);
                        if (demo.progress!==1 || demo.reveal!==1) throw Error("static scene");
                    }
                    GlobalConfig.appearance.reducedMotion=false;
                    demo.play(0);
                    phase=3;
                });
            }
            if (phase===3 && demo.progress>0 && demo.progress<0.4) {
                if(demo.rows.length!==3 || demo.shortcut!=="Super + Space") throw Error("initial list");
                phase++;
            }
            if (phase===4 && demo.progress===1) {
                if (demo.rows.length!==1 || demo.query.length!==4) throw Error("filter");
                demo.play(1);
                demo.play(3);
                PerformancePolicy.locked=true;
                if (demo.progress!==1 || demo.motion) throw Error("interruption");
                demo.width=320;
                demo.play(4);
                phase++;
            } else if (phase===5) {
                if (demo.width!==320 || demo.implicitHeight<250) throw Error("narrow demo");
                phase++;
                demo.grabToImage(result=>{
                    result.saveToFile(Quickshell.env("HOME")+"/actions.png");
                    console.log("CAMERA_OK"); Qt.quit();
                });
            }
        }
    }
    Timer {interval:8500;running:true;onTriggered:Qt.exit(1)}
}""")
    env = dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,
               XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
               HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
               QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),
               LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    # Wizard checks for pending configuration changes. Own its real watcher
    # so it cannot re-create the control socket during profile cleanup.
    env.update(HICS_CONFIG_NO_SYSTEMD="1", XDG_DATA_HOME=directory)
    watcher = subprocess.Popen([sys.executable, shell/"assets/configuration_manager.py", "watch"], env=env)
    try:
        deadline = time.monotonic() + 8
        while not any(base.glob("hics-configuration-*/state.json")):
            if watcher.poll() is not None or time.monotonic() >= deadline:
                raise RuntimeError("Tour configuration service did not start")
            try:
                watcher.wait(timeout=.05)
            except subprocess.TimeoutExpired:
                pass
        result = subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=12)
        assert watcher.poll() is None, "Tour configuration service exited early"
    finally:
        if watcher.poll() is None:
            watcher.terminate()
        try:
            watcher.wait(timeout=5)
        except subprocess.TimeoutExpired:
            watcher.kill()
            watcher.wait()
            raise
    output=result.stdout+result.stderr
    assert result.returncode==0 and "CAMERA_OK" in output,output[-2000:]
    assert not any(msg in output for msg in ("TypeError:", "ReferenceError:", "Binding loop")),output[-2000:]
    if os.environ.get("HICS_PREVIEW_OUTPUT"):
        shutil.copy(base/"preview.png",os.environ["HICS_PREVIEW_OUTPUT"])
        shutil.copy(base/"actions.png",os.environ["HICS_PREVIEW_OUTPUT"]+".actions.png")
    print("PASS: tour camera, five actions, remapped keys, filtering, narrow layout, lock and reduced motion")
