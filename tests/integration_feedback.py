"""Check built-in settings migration and the dock preview on a private configuration."""
import os, json
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("HICS_TEST_DATA", "/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    (base/"hics").mkdir()
    legacy = {"enabled":{"night-light":True,"ui-sounds":True}, "recoveryMode":True,
              "settings":{"night-light":{"temperature":4100},"ui-sounds":{"globalClickVolume":42}}}
    (base/"hics/plugins.json").write_text(json.dumps(legacy))
    shell = base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","plugins","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.nexus.common
import qs.services
ShellRoot {
    FloatingWindow {
        id: host
        implicitWidth: 620; implicitHeight: 620; visible:true
        Column {
            width: parent.width
            FeedbackSettings {id:night; width: parent.width; sounds:false}
            FeedbackSettings {id:audio; width: parent.width; sounds:true}
            DockMotionPreview {id:preview; width: parent.width}
        }
    }
    Timer {
        interval:120; running:true; repeat:true
        property int step:0
        onTriggered: {
            if (!DesktopFeedback.ready || DesktopFeedback.writing || DesktopFeedback.pending) return;
            if (step===0) {
                if (audio.soundChoices.length!==54 || audio.options.globalClickVolume!==42 ||
                    !audio.options.enabled || night.options.temperature!==4100 || !night.options.enabled) throw Error("migration");
                night.opened=true;
                DesktopFeedback.update("night",{temperature:3900});
            } else if (step===1) {
                night.opened=false;audio.opened=true;
                DesktopFeedback.update("sounds",{quiet:false});
                DesktopFeedback.update("sounds",{globalKey:true});
            } else if (step===2) {
                audio.opened=false;
                const items=preview.children.filter(x=>x.objectName.startsWith("motionPreview-"));
                if (items.length!==3 || items[0].x+items[0].width>items[1].x || items[1].x+items[1].width>items[2].x)
                    throw Error("preview collision");
                preview.grabToImage(result=>{
                    result.saveToFile(Quickshell.env("HOME")+"/preview.png");
                    console.log("FEEDBACK_OK"); Qt.quit();
                });
            }
            step++;
        }
    }
    Timer {interval:5000;running:true;onTriggered:Qt.exit(1)}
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
    assert result.returncode==0 and "FEEDBACK_OK" in output,output[-2000:]
    assert not any(msg in output for msg in ("TypeError:", "ReferenceError:", "Binding loop")),output[-2000:]
    if os.environ.get("HICS_PREVIEW_OUTPUT"):
        shutil.copy(base/"preview.png",os.environ["HICS_PREVIEW_OUTPUT"])
    saved=json.loads((base/"hics/desktop-feedback.json").read_text())
    assert saved["night"]["temperature"]==3900 and saved["sounds"]["globalKey"] and not saved["sounds"]["quiet"]
    assert json.loads((base/"hics/plugins.json").read_text())==legacy
    print("PASS: built-in controls without extensions, legacy settings, simultaneous edits and dock geometry")
