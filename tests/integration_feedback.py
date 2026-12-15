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
    picker=shell/"modules/nexus/common/FeedbackSettings.qml"
    picker.write_text(picker.read_text().replace("id: root", "id: root; readonly property var library: soundLoader.item",1)
                      .replace("        Loader {", "        Loader { id: soundLoader",1))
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
                if (audio.soundChoices.length!==64 || audio.options.globalClickVolume!==42 ||
                    !audio.options.enabled || night.options.temperature!==4100 || !night.options.enabled) throw Error("migration");
                const core=DesktopFeedback.basicEvents;
                if (core.length!==25 || core.some(k=>!audio.options[k]) || !audio.options.usbIn || !audio.options.usbOut)
                    throw Error("missing core sounds");
                const old={enabled:true, quiet:false, usbInVolume:17};
                for (const item of audio.soundChoices)
                    old[item.value]=["message","capture","plug","unplug","installStart","installDone","installFail"].includes(item.value);
                for (const usb of [false,true]) {
                    old.usbIn=old.usbOut=usb;
                    const upgraded=DesktopFeedback.upgradeSounds(old);
                    if (core.some(k=>!upgraded[k]) || upgraded.usbInVolume!==17 || upgraded.quiet || upgraded.globalClick)
                        throw Error("legacy sound defaults");
                }
                old.usbOut=false;
                if (DesktopFeedback.upgradeSounds(old).usbOut) throw Error("custom profile overwritten");
                const manual=DesktopFeedback.withBasicEvents({click:true,usbIn:false});
                if (!manual.click || !manual.usbIn) throw Error("additive preset");
                DesktopFeedback.update("sounds",{usbIn:false,enabled:false});
                DesktopFeedback.update("sounds",{enabled:true});
                if (audio.options.usbIn || !audio.options.usbOut) throw Error("master switch reset");
                night.opened=true;
                DesktopFeedback.update("night",{temperature:3900});
            } else if (step===1) {
                night.opened=false;audio.opened=true;
                DesktopFeedback.update("sounds",{quiet:false});
                DesktopFeedback.update("sounds",{globalKey:true});
            } else if (step===2) {
                const library=audio.library;
                if (!library || library.themes.length<4) return;
                const keys=library.groups.map(group=>group[1]).join(" ").split(" ");
                if (keys.length!==64 || library.events.some(item=>!keys.includes(item.value))) throw Error("event groups");
                library.applyTheme(library.themes.find(t=>t.value.id==="dew").value);
                if (!library.path.endsWith("dew/message.wav")) throw Error("theme was not applied: "+library.path);
                library.request("clip",library.path);
            } else if (step===3) {
                if (!audio.library.custom) return;
                if (!audio.library.path.includes("/sounds/clips/")) throw Error("missing imported clip");
                audio.copySound("login");
                if (!audio.library.path.endsWith("dew/login.wav")) throw Error("copy");
                DesktopFeedback.update("sounds",{messageFile:DesktopFeedback.defaults.messageFile});
                if (audio.library.custom || !audio.library.path.endsWith("dew/message.wav")) throw Error("reset");
            } else if (step===4) {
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
    assert saved["sounds"]["scheme"]=="dew" and len(saved["sounds"]["schemeFiles"])==64
    assert saved["sounds"]["eventDefaultsVersion"]==1 and not saved["sounds"]["usbIn"] and saved["sounds"]["usbOut"]
    assert saved["night"]["temperature"]==3900 and saved["sounds"]["globalKey"] and not saved["sounds"]["quiet"]
    assert json.loads((base/"hics/plugins.json").read_text())==legacy
    print("PASS: built-in controls without extensions, legacy settings, simultaneous edits and dock geometry")
