"""Exercise panel presets in a temporary profile."""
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
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.nexus
import qs.modules.nexus.pages
import qs.services
import "utils/scripts/panel-layout.js" as Layouts
import qs.modules.nexus.common
ShellRoot {
    Item {
        NexusState { id: nexus }
        StatusbarLayoutPage { id: page; nState:nexus; width:700; height:500 }
    }
    Timer {
        interval:180; running:true; repeat:true
        property int phase:0
        onTriggered: {
            if (!BarPresets.ready) return;
            const names=["full","islands","notch","pill","island-top-center"];
            if (phase<names.length) {
                const name=names[phase];
                if (!BarPresets.choose(name) || BarPresets.surface!==name) throw Error("preset");
                if (!page.leftWidgets.includes("logo")) throw Error("widget");
                ++phase;
                return;
            }
            const legacy=["logo","spacer","activeWindow","spacer","tray","clock","power"].map(id=>({id}));
            const sides=Layouts.clockSides(legacy,5);
            if(sides[0].map(e=>e.id).join()!=="logo,activeWindow" || sides[1].map(e=>e.id).join()!=="tray,power")throw Error("clock split");
            const items=[{x:0,width:40},{x:48,width:50},{x:106,width:42}];
            for(const right of [false,true]){
                const pages=Layouts.overflowPages(items,148,100,right);
                if(pages.length!==2 || pages[0].size!==(right?100:98) || pages[1].start!==(right?108:106))throw Error("panel paging");
            }
            const data=Layouts.normalize({regions:{left:["clock","clock","unknown"],right:["clock"]},visibility:{clock:false}});
            if (data.regions.left.join(",")!=="clock,logo,workspaces" || data.visibility.clock || data.regions.right.includes("clock")) throw Error("migration");
            if (data.regions.center.includes("tasks")) throw Error("unexpected task list");
            const optional=Layouts.normalize({regions:{right:["tasks"]}});
            if (!optional.visibility.tasks || !optional.regions.right.includes("tasks")) throw Error("task list placement");
            optional.visibility.tasks=false;
            if (Layouts.normalize(optional).visibility.tasks) throw Error("hidden task list");
            if (BarPresets.choose("bad")) throw Error("invalid");
            console.log("PANEL_OK"); Qt.quit();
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
    assert result.returncode==0 and "PANEL_OK" in output,output[-3000:]
    data=json.loads((base/"hics/bar-preset.json").read_text())
    assert data["surface"]=="island-top-center" and data["autohide"]=="always",data
    assert len(set(sum(data["regions"].values(),[])))==10,data
    print("PASS: panel presets, layout and visibility")
