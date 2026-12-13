"""Check the real OSD numeric label at narrow, normal and enlarged sizes."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("HICS_TEST_DATA", "/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    shell = base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.components.controls
ShellRoot {
    PanelWindow {
        color: "transparent"; mask: Region {}
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: 100; implicitHeight: 220
        FilledSlider {id: slider; width:30; height:200; icon:"volume_up"; to:1.5; showNumber:true}
    }
    Timer {
        property int step: 0
        interval: 80; running:true; repeat:true
        onTriggered: {
            const label = slider.handle.children[0].children.find(c=>c.objectName==="osdNumber");
            if (step>0 && (!label || label.text !== String(Math.round(slider.value*100))
                    || label.truncated || label.contentWidth*label.scale > label.width+1 || label.contentHeight*label.scale > label.height+1))
                { console.error("OSD_FAILURE",step,slider.width,slider.value,label,label?.text,label?.truncated,label?.contentWidth,label?.width,label?.contentHeight,label?.height);Qt.exit(2);return; }
            if (step===9) { console.log("OSD_VALUES_OK"); Qt.quit(); return; }
            slider.width = [24,30,45][Math.floor(step/3)];
            slider.value = [0.01,1,1.5][step%3];
            step++;
        }
    }
    Timer {interval:3000;running:true;onTriggered:Qt.exit(1)}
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
    assert result.returncode==0 and "OSD_VALUES_OK" in output,output[-3000:]
    print("PASS: OSD labels fit at 24, 30 and 45 px")
