"""Exercise control center in a temporary profile."""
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
    apps = base/"applications"
    apps.mkdir()
    (apps/"org.hics.Test.desktop").write_text("[Desktop Entry]\nType=Application\nName=Panel fixture\nExec=/usr/bin/true\n")
    shell = base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.services
import qs.components
import qs.modules.session as Session
import Hyprstack.Services
ShellRoot {
    Item {
        Session.HoldAction {
            id:probe
            label:"Probe"; icon:"lock"; holding:false
            property int confirmations:0
            onConfirmed:++confirmations
        }
        ScreenState {id:state; modelData:Quickshell.screens[0]}
        Session.ControlTiles {
            id: networkTiles
            width: 300
            screenState: state
            function findMenu(item) {
                if (item.objectName==="quickNetworkMenu") return item;
                for (const child of item.children) {
                    const menu=findMenu(child);
                    if (menu) return menu;
                }
                return null;
            }
        }
        Session.ControlCenter {
            id:panel
            function card(item) {
                if (item.objectName==="control-plugin-fixture") return item;
                for (const child of item.children) {
                    const found=card(child);
                    if (found) return found;
                }
                return null;
            }
            maxWidth:360; maxHeight:420
            screenState:state
            running:state.session
        }
    }
    Timer {
        interval:250; running:true; repeat:true
        property int phase:0
        onTriggered: {
            if (phase===0) {
                if (!ControlLayout.ready) return;
                const app=ApplicationCatalogue.applications.values.find(a=>a.name==="Panel fixture");
                if (!app) return;
                ControlLayout.pin(app.id);
                const key="app:"+app.id;
                if (ControlLayout.publish(app.id,JSON.stringify({text:"Test",progress:0.4}))!=="ok"
                    || ControlLayout.reports[key]?.progress!==0.4
                    || ControlLayout.publish(app.id,JSON.stringify({text:"Test",command:"ignored"}))!=="invalid")
                    throw Error("applet update");
                ControlLayout.unpin(key);
                if (ControlLayout.reports[key] || ControlLayout.tiles.includes(key)) throw Error("unpin");
                const ids="identity cpu cpuTemperature liveGraph memory gpu network disk battery wifi bluetooth ethernet vpn mediaArtwork mediaTrack mediaTransport volume brightness lock sleep logout restart powerOff nightLight keepAwake doNotDisturb micMute gamingMode panelSettings pluginCards".split(" ");
                ControlLayout.load({order:["media","media","bad"],hidden:ids.concat(["unknown","graph"])});
                if (ids.some(k=>ControlLayout.shown(k)) || ControlLayout.hidden.length!==ids.length ||
                    ControlLayout.order.length!==ControlLayout.blocks.length || ControlLayout.shown("graph"))
                    throw Error("normalization");
                ControlLayout.reset();
                const saved=ControlLayout.snapshot();
                ControlLayout.moveTile("vpn",0);
                ControlLayout.resize("vpn","2x2");
                ControlLayout.resize("vpn","9x9");
                if (ControlLayout.tiles[0]!=="vpn" || ControlLayout.resized("vpn")!=="2x2")
                    throw Error("tile editing");
                ControlLayout.load(saved);
                if (ControlLayout.tiles[0]!=="wifi" || ControlLayout.resized("vpn")!=="1x1"
                    || ControlLayout.publish("missing.desktop","null")!=="not-pinned")
                    throw Error("restore or unpinned report");
                Plugins.registerApi("fixture",{isolatedState:{slots:{panel:[{type:"heading",text:"Hello"}]}}});
                Plugins.plugins=[{id:"fixture",enabled:true,entryPoints:{panel:{format:"declarative",url:"fixture"}}}];
                state.toggleControlCenter();
                if (state.withVitals) throw Error("unexpected system load");
                state.toggleControlCenter(true);
                if (!state.session || !state.withVitals) throw Error("load upgrade");
                probe.holding=true;
                networkTiles.expand("ethernet");
                phase=1;
            } else if (phase===1) {
                const menu=networkTiles.findMenu(networkTiles);
                if (!menu?.embedded || menu.width>networkTiles.width || !menu.connectionList)
                    throw Error("expanded network menu");
                networkTiles.detail="";
                probe.holding=false;
                phase=2;
            } else if (phase===2) {
                if (!Number.isFinite(ControlVitals.values.cpu)) return;
                if (probe.confirmations) throw Error("premature confirmation");
                if (!panel.card(panel)?.item) return;
                ControlLayout.flip("pluginCards");
                probe.holding=true;
                if (!Number.isFinite(ControlVitals.values.memory) || panel.implicitHeight>420 || panel.implicitWidth>360)
                    throw Error("metrics or geometry");
                panel.maxWidth=720;
                panel.editing=true;
                ControlLayout.move("actions",0);
                ControlLayout.flip("vitals");
                phase=3;
            } else if (phase===3) {
                if (Object.keys(ControlVitals.values).length) throw Error("background samples");
                panel.editing=false;
                phase=4;
            } else if (phase===4) {
                if (Object.keys(ControlVitals.values).length || panel.card(panel)) throw Error("hidden blocks");
                state.toggleControlCenter();
                phase=5;
            } else if (++phase>=8) {
                if (probe.confirmations!==1) throw Error("confirmation count");
                if (Object.keys(ControlVitals.values).length || state.session) throw Error("stop");
                console.log("CENTER_OK"); Qt.quit();
            }
        }
    }
    Timer {interval:5000;running:true;onTriggered:Qt.exit(1)}
}""")
    env = dict(os.environ,HOME=directory,XDG_DATA_HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,
               XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
               HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
               QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),
               LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result = subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=8)
    output=result.stdout+result.stderr
    assert not any(error in output for error in ("TypeError:", "ReferenceError:", "Binding loop detected")),output[-3000:]
    assert result.returncode==0 and "CENTER_OK" in output,output[-3000:]
    saved=json.loads((base/"hics/control-center.json").read_text())
    assert saved["order"][0]=="actions" and saved["hidden"]==["panelSettings","pluginCards","vitals"],saved
    print("PASS: control center, vitals, hold, cancel and release")
