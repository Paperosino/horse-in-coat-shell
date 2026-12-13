pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.Config
import Hyprstack.I18n
import qs.utils
import "../utils/scripts/panel-layout.js" as Layouts

Singleton {
    id: root
    property string surface: "full"
    property string error: ""
    property bool ready: false
    property var saved: null
    signal applied()

    function save() {
        if (!ready) return;
        saved=Layouts.capture(GlobalConfig.bar,surface);
        file.setText(JSON.stringify(saved,null,2)+"\n");
    }
    function apply(data) {
        if (!ready || !data || !Layouts.surfaces.includes(data.surface)) return false;
        const next=Layouts.normalize(data);
        const bar=GlobalConfig.bar;
        bar.entries.clear();
        for (const zone of Layouts.regions) {
            if (zone!=="left") bar.entries.insert({id:"spacer",enabled:true});
            for (const id of next.regions[zone])
                bar.entries.insert({id,enabled:next.visibility[id]});
        }
        bar.showNotifications=next.visibility.notifications;
        bar.persistent=next.autohide==="off";
        if (!bar.persistent) {
            bar.showOnHover=true;
            bar.smartHide=next.autohide==="smart";
        }
        surface=next.surface;
        save();
        applied();
        return true;
    }
    function choose(name) {
        if (!Layouts.surfaces.includes(name)) return false;
        const next=Layouts.capture(GlobalConfig.bar,name);
        if (name==="island-top-center" || name==="notch") {
            next.regions={left:["logo","workspaces"],center:["activeWindow","clock","layoutSwitcher"],
                right:["plugins","tray","statusIcons","notifications","power"]};
            next.autohide=name==="notch" ? "smart" : "always";
        } else {
            next.regions=Layouts.defaults;
            next.autohide=name==="pill" ? "smart" : "off";
        }
        return apply(next);
    }

    FileView {
        id:file
        path: Paths.config+"/bar-preset.json"
        watchChanges:true
        printErrors:false
        atomicWrites:true
        blockWrites:false
        onFileChanged: reload()
        onLoaded: {
            try {
                const data=JSON.parse(text());
                if (!data?.regions || !Layouts.surfaces.includes(data.surface)) throw Error();
                root.saved=Layouts.normalize(data);
                root.surface=root.saved.surface;
                root.error="";
                root.ready=true;
            } catch (_) {
                root.ready=false;
                root.error=Tr.tr("Cannot read bar-preset.json");
            }
        }
        onLoadFailed: err=>{
            root.ready=err===FileViewError.FileNotFound;
            if (root.ready) {root.surface="full";root.saved=null;root.error="";}
            else root.error=Tr.tr("Cannot read bar-preset.json");
        }
        onSaveFailed: root.error=Tr.tr("Cannot save panel preset")
    }
    IpcHandler {
        target:"barPreset"
        function select(name:string):string {return root.choose(name) ? "ok" : "invalid or unavailable preset";}
        function restore():string {return root.apply(root.saved) ? "ok" : "no saved preset";}
        function widgets():string {return Layouts.ids.join(" ");}
        function showWidget(id:string, enabled:bool):string {
            if (!Layouts.ids.includes(id)) return "unknown widget";
            const data=Layouts.capture(GlobalConfig.bar,root.surface);
            data.visibility[id]=enabled;
            return root.apply(data) ? "ok" : "preset unavailable";
        }
    }
}
