"""Local fixture: load, query, activate and unload extension entry points."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
DATA=Path(os.getenv("HICS_TEST_DATA","/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base=Path(directory)
    plug=base/"hics/plugins/fixture"
    plug.mkdir(parents=True)
    (base/"hics/plugins.json").write_text(json.dumps({"enabled":{"fixture":True}}))
    (plug/"manifest.json").write_text(json.dumps(dict(id="fixture", name={"ru":"Тест","en":"Test"},
        launcher="Provider.qml",menuComponent="Menu.qml",sidebarWidget="Card.qml",barWidget="Bar.qml",
        settingsNear="display",enabledByDefault=True)))
    (plug/"Provider.qml").write_text("""import QtQuick
QtObject {
    required property var plugin
    required property string pluginId
    property string prefix:"demo"
    property bool global:true
    property string activated:""
    signal changed()
    function query(text,prefixed) {
        plugin.setSetting("unexpected",true);
        return [{id:pluginId,title:text,subtitle:String(prefixed)}];
    }
    function activate(id,row) { activated=id+row.title; }
}""")
    (plug/"Menu.qml").write_text('import QtQuick\nItem {required property var menu; required property var plugin}')
    (plug/"Card.qml").write_text('import QtQuick\nItem {required property string screenName; implicitHeight:30}')
    (plug/"Bar.qml").write_text('import QtQuick\nItem {required property var barWindow; required property string screenName}')
    shell=base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","plugins","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.extensions
import qs.modules.launcher
import qs.components.controls
import qs.services
ShellRoot {
    id: root
    property bool closed:false
    Process { id:change; command:["sed","-i","s/title:text/title:text+'!'/","FIXTURE_PATH"];onExited:code=>{if(code!==0)throw Error("edit");Plugins.reloadCode()} }
    PluginHost {}
    FloatingWindow {
        id: host
        visible:true;implicitWidth:400;implicitHeight:200
        PluginSlot {id:menu;pluginId:"fixture";slot:"menuComponent";menuHost:QtObject {function close(){root.closed=true;}}}
        PluginSlot {id:bar;pluginId:"fixture";slot:"barWidget"}
        PluginSlot {id:side;pluginId:"fixture";slot:"sidebarWidget"}
        SearchBar {id:field;text:"demo alpha"}
        AppList {id:search;search:field;screenState:ShellState.forScreen(host.screen);active:true;width:300;height:120}
    }
    Timer {
        interval:80;running:true;repeat:true
        property int phase:0
        onTriggered:{
            if (!phase && search.extensionRows.length && menu.item && bar.item && side.item) {
                if (search.requestedState!=="actions" || search.count!==1) throw Error("launcher model");
                if (bar.item.barWindow!==host || !side.item.screenName || search.extensionRows[0].name!=="alpha" || search.extensionRows[0].desc!=="true") throw Error("properties");
                if (menu.item.plugin.skin.ms(0)!==0) throw Error("skin");
                menu.item.menu.close();
                search.extensionRows[0].onClicked({screenState:{launcher:true}});
                if (!root.closed || Plugins.providers[0].activated!=="fixturealpha") throw Error("activate");
                field.text="beta"; phase=1;
            } else if (phase===1 && search.extensionRows[0]?.name==="beta") {
                if (search.extensionRows[0].desc!=="false") throw Error("global");
                change.running=true;phase=2;
            } else if (phase===2 && !Plugins.busy && search.extensionRows.length && Plugins.providers[0]?.activated==="" && search.extensionRows[0]?.name==="beta!") {
                Plugins.setEnabled("fixture",false);phase=3;
            } else if (phase===3 && !Plugins.busy && !Plugins.providers.length && !menu.item && !search.extensionRows.length) {
                console.log("SLOTS_OK");Qt.quit();
            }
        }
    }
    Timer {interval:6000;running:true;onTriggered:{console.error("SLOTS_TIMEOUT",Plugins.error,JSON.stringify(Plugins.runtimeErrors),Plugins.providers.length,search.extensionRows.length);Qt.exit(1)}}
}""".replace("FIXTURE_PATH",str(plug/"Provider.qml")))
    env=dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,XDG_DATA_HOME=directory,
        XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
        HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),QML_IMPORT_PATH=str(DATA/"qml"),
        QML2_IMPORT_PATH=str(DATA/"qml"),LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result=subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=10)
    output=result.stdout+result.stderr
    assert result.returncode==0 and "SLOTS_OK" in output and "Binding loop" not in output,output[-2000:]
    assert "unexpected" not in (base/"hics/plugins.json").read_text()
    print("PASS: visual slots, query/activate, hot reload, disable and read-only settings")
