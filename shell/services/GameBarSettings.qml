pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.I18n
import qs.utils

Singleton {
    id:root
    readonly property var defaults:({snapReach:9,snapGrid:24,spring:3.2,damping:0.58})
    property var prefs:defaults
    property bool ready:false
    property bool writing:false
    property bool changed:false
    property string error:""
    function update(key,value) {
        if (!ready) return;
        prefs=key ? Object.assign({},prefs,{[key]:value}) : defaults;
        changed=true;
        delay.restart();
    }
    function flush() {
        if (!changed || writing) return;
        changed=false;
        writing=true;
        file.setText(JSON.stringify(prefs)+"\n");
    }
    Timer {id:delay;interval:100;onTriggered:root.flush()}
    FileView {
        id:file
        path:Paths.config+"/game-bar.json"
        printErrors:false
        watchChanges:true
        atomicWrites:true
        blockWrites:false
        onFileChanged:if (!root.changed && !root.writing) reload()
        onLoadFailed:err=>{
            root.ready=err===FileViewError.FileNotFound;
            if (root.ready) root.prefs=root.defaults;
            else root.error=Tr.tr("Cannot read game-bar.json")
        }
        onSaved:{root.writing=false;root.error="";root.flush();}
        onSaveFailed:{
            root.writing=false;
            root.changed=false;
            root.error=Tr.tr("Cannot save game bar settings");
            reload();
        }
        onLoaded:{
            if (root.changed || root.writing) return;
            try {
                const obj=JSON.parse(text());
                if (!obj || Array.isArray(obj) || typeof obj!=="object") throw Error();
                function option(key,min,max) {
                    return Number.isFinite(obj[key]) ? Math.max(min,Math.min(max,obj[key])) : root.defaults[key];
                }
                root.prefs={snapReach:option("snapReach",0,48),snapGrid:option("snapGrid",8,96),
                    spring:option("spring",0.1,5),damping:option("damping",0.1,1)};
                root.ready=true;
            } catch (_) {
                root.ready=false;
                root.error=Tr.tr("Cannot read game-bar.json");
            }
        }
    }
}
