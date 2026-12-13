pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.Config
import Hyprstack.I18n
import qs.components.misc
import qs.services
import qs.utils

Scope {
    id: root
    required property bool blocked
    required property bool selecting
    property string current:""
    property bool capturing:false
    readonly property bool suspended:blocked || selecting || capturing || ["starting","selecting"].includes(Recorder.state)
    property var prefs:({snapReach:9,snapGrid:24,spring:3.2,damping:0.58})
    function toggle() {
        if (suspended || Onboarding.running) return;
        const name=Hypr.focusedMonitor?.name ?? Quickshell.screens[0]?.name;
        if (!name) return;
        current=current===name ? "" : name;
    }
    onSuspendedChanged:if(suspended) current=""
    Connections {
        target:Quickshell
        function onScreensChanged() {
            if (!Quickshell.screens.some(s=>s.name===root.current)) root.current="";
        }
    }
    FileView {
        path:Paths.config+"/game-bar.json"
        printErrors:false
        watchChanges:true
        onFileChanged:reload()
        onLoaded:{
            try {
                const obj=JSON.parse(text());
                function option(key,min,max,fallback) {
                    return Number.isFinite(obj[key]) ? Math.max(min,Math.min(max,obj[key])) : fallback;
                }
                root.prefs={snapReach:option("snapReach",0,48,9),snapGrid:option("snapGrid",8,96,24),
                    spring:option("spring",0.1,5,3.2),damping:option("damping",0.1,1,0.58)};
            } catch (_) {console.warn("Invalid game-bar.json");}
        }
    }
    CustomShortcut {
        name:"gameBar"
        description:"Toggle game bar"
        onPressed:root.toggle()
    }
    IpcHandler {
        target:"gameBar"
        function toggle():void {root.toggle();}
        function visible():bool {return !!root.current;}
    }
    function capture(mode,geometry) {
        if (capturing || blocked) return;
        capturing=true;
        Qt.callLater(()=>{
            if (blocked) {capturing=false;return;}
            if (mode==="record") {
                Recorder.start();
                capturing=false;
            } else {
                shot.command=["hics","screenshot",...(mode==="region" ? ["--region","slurp"] :
                    mode==="window" ? ["--region="+geometry] : [])];
                shot.running=true;
            }
        });
    }
    Process {
        id:shot
        onRunningChanged: if (!running) root.capturing=false
        onExited:(code,status)=>{
            if (code || status) Notifs.lastError=Tr.tr("Unable to capture the game");
            root.capturing=false;
        }
    }
    Variants {
        model:Quickshell.screens
        delegate:Scope {
            id:output
            required property ShellScreen modelData
            readonly property bool opened:root.current===modelData.name
            property var pinned:[]
            property var positions:({})
            readonly property bool shown:!root.suspended && (opened || (pinned.length>0 && !Recorder.busy))
            onShownChanged:{
                if (shown) {release.stop(); window.active=true;}
                else if (root.suspended || Recorder.busy || GlobalConfig.appearance.reducedMotion) window.active=false;
                else release.restart();
            }
            Timer {id:release;interval:160;onTriggered:if (!output.shown) window.active=false}
            LazyLoader {
                id:window
                active:false
                GameWindow {
                    screen:output.modelData
                    controller:root
                    stateOwner:output
                }
            }
        }
    }
}
