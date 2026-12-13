"""Exercise the actual page with many shortcuts, including recycling at the end."""
import os, shutil, subprocess, tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
DATA=Path(os.getenv("HICS_TEST_DATA","/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    shell=Path(directory)/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","plugins","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.nexus
import qs.modules.nexus.pages
ShellRoot {
    id: root
    property NexusState nav:NexusState {}
    property QtObject fake: QtObject {
        property var actions:Array.from({length:1000},(_,i)=>({id:"test"+i,description:"Test "+i,keys:["SUPER + "+i]}))
        property var settings:({profile:"hics"})
        property string error:""
        function conflicts(){return []}
        function refresh(){}
    }
    FloatingWindow {
        visible:true;implicitWidth:780;implicitHeight:600
        ShortcutEditorPage {id:page;anchors.fill:parent;nState:root.nav;backend:root.fake}
    }
    function find(item) {
        if (item.objectName==="shortcutRows")return item;
        for (const child of item.children??[]) {const found=find(child);if(found)return found}
        return null;
    }
    Timer {
        interval:180;running:true;repeat:true
        property int phase:0
        onTriggered:{
            const rows=root.find(page), f=page.flickable;
            if(!rows || f.contentHeight<30000 && phase<2)return;
            if(phase===0){
                f.contentY=f.contentHeight-f.height;
                ++phase;
            } else if(phase===1){
                const last=rows.itemAtIndex(999);
                if(!last || last.action.id!=="test999")return;
                console.log("ROWS",rows.contentItem.children.length,rows.count);
                if(rows.contentItem.children.length>40)throw Error("Unbounded delegates");
                page.query="Test 999";++phase;
            } else if(rows.count===1 && rows.itemAtIndex(0)?.action.id==="test999"){
                rows.itemAtIndex(0).clicked(null);
                if(page.editing.id!=="test999")throw Error("Stale click");
                console.log("SHORTCUT_LIST_OK");Qt.quit();
            }
        }
    }
    Timer{interval:5500;running:true;onTriggered:Qt.exit(1)}
}""")
    env=dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_CACHE_HOME=directory,XDG_DATA_HOME=directory,XDG_STATE_HOME=directory,
             XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
             QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),LD_LIBRARY_PATH=str(DATA/"qs/lib"),
             DBUS_SESSION_BUS_ADDRESS="unix:path="+directory+"/absent")
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result=subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=10)
    output=result.stdout+result.stderr
    assert result.returncode==0 and "SHORTCUT_LIST_OK" in output and not any(e in output for e in ("Binding loop","ReferenceError","TypeError")),output[-2300:]
    print(next(line for line in output.splitlines() if "ROWS" in line))
