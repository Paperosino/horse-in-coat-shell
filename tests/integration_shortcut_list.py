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
import Hyprstack.Config
import qs.modules.nexus
import qs.modules.nexus.pages
ShellRoot {
    id: root
    property NexusState nav:NexusState {}
    property QtObject fake: QtObject {
        property var actions:Array.from({length:1000},(_,i)=>({id:"test"+i,description:"Test "+i,keys:["SUPER + "+i]}))
        property var settings:({profile:"hics"})
        property string error:""
        property var saved: ({})
        function conflicts(id,key,submap){return key==="SUPER + X"?[{description:"Existing action"}]:[]}
        function save(action){saved=action}
        function refresh(){}
    }
    FloatingWindow {
        id: win
        visible:true;implicitWidth:780;implicitHeight:600
        contentItem.Config.screen: screen.name
        contentItem.Tokens.screen: screen.name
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
            if(phase===3){
                page.recording=true;
                page.forceRecorderFocus();
                ++phase;
            } else if(phase===4){
                if(!page.recording)throw Error("Recorder never acquired focus");
                win.contentItem.forceActiveFocus();
                ++phase;
            } else if(phase===5){
                if(page.recording || page.chord!=="ALT + Tab")throw Error("Focus loss failed to cancel recording");
                console.log("SHORTCUT_LIST_OK");Qt.quit();
            } else if(phase===0){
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
                const action = {id:"group", description:"Windows: Next window", keys:["ALT + Tab","SUPER + Tab"]};
                page.begin(action);
                page.flag("repeating",true);
                page.save();
                if(root.fake.saved.keys.join("|")!==action.keys.join("|"))throw Error("A flags-only edit lost a shortcut");
                page.begin(action);
                page.addChord();
                if(page.chordIndex!==2 || !page.missingChord)throw Error("No empty slot");
                page.editChord("SUPER + X");
                page.chordIndex=0;
                if(page.conflicts.length!==1)throw Error("Conflict missed on another combination");
                page.save();
                if(!page.hasEditor)throw Error("Conflict saved");
                page.chordIndex=2;
                page.editChord("CTRL + F9");
                page.chordIndex=1;
                page.removeChord();
                if(page.chord!=="CTRL + F9" || page.conflicts.length)throw Error("Wrong slot after removal");
                page.save();
                if(root.fake.saved.keys.join("|")!=="ALT + Tab|CTRL + F9" || action.keys[1]!=="SUPER + Tab")
                    throw Error("Multiple key edit failed or modified source");
                if(Quickshell.env("HICS_TEST_RECORDER_FOCUS")){
                    page.begin(action);
                    ++phase;
                    return;
                }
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
