"""Exercise audio settings in a temporary profile."""
import json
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
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","extras","__pycache__"))
    # Exercise the actual switch handler without enabling a filter on the host.
    section = shell/"modules/nexus/common/EqualizerSection.qml"
    section.write_text(section.read_text().replace("checked: Equalizer.bypass", """
                id: bypassSwitch
                checked: Equalizer.bypass
                Connections {
                    target: root
                    function onEditingChanged() {
                        if (root.editing) {
                            bypassSwitch.toggle();
                            bypassSwitch.toggled();
                        }
                    }
                }"""))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.nexus
import qs.modules.nexus.pages
import qs.services
import qs.modules.nexus.common
ShellRoot {
    Item {
        NexusState { id: nexus }
        SchemaGroup {
            id: group
            stateModel: nexus
            source: QtObject { property real gain: 0.1; property bool active: false }
            rows: [{ctl:"step", key:"gain", label:"Volume step", pct:true, adv:true,
                    when:s=>s.active, caps:["sound"], hostCaps:["supported"]}]
            hostCapabilities: ({supported:true})
        }
        AudioPage { nState:nexus; width:620; height:460 }
        EqualizerSection {id: section; width:360}
    }
    Timer {
        interval:150; running:true; repeat:true
        property int phase:0
        onTriggered: {
            if (!Equalizer.ready || Equalizer.writing || Equalizer.dirty) return;
            if (phase===0) {
                const row=group.children.find(c=>c.objectName==="gain");
                if (!row || row.visible) throw Error("schema gates");
                group.source.active=true;
                group.capabilities={sound:true};
                if (row.visible) throw Error("advanced");
                nexus.searchTarget="gain";
                if (!row.visible || row.value!==10) throw Error("search");
                row.edited(25);
                if (group.source.gain!==0.25) throw Error("write");
                group.source.active=false;
                if (row.visible) throw Error("when");
                section.editing=true;
                Equalizer.selectPreset(1);
                Equalizer.setBand(5,4.25);
                if (!Equalizer.bypass) throw Error("bypass switch");
                ++phase;
                return;
            }
            if (Equalizer.preset!==-1 || Equalizer.gains[5]!==4.5) throw Error("gain");
            console.log("EQ_OK"); Qt.quit();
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
    assert result.returncode==0 and "EQ_OK" in output,output[-3000:]
    data=json.loads((base/"hics/equalizer.json").read_text())
    assert data==dict(enabled=False,bypass=True,gains=[5,5,4,2,0,4.5,0,0,0,0]),data
    print("PASS: equalizer profile and concurrent changes")
