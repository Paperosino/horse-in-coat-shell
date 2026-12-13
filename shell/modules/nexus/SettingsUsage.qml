pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.I18n
import qs.utils

Singleton {
    id: root
    property bool ready: false
    property bool counting: true
    property bool remember: false
    property var visits: ({})
    property var recent: []
    property bool writing: false
    property bool dirty: false
    property string error: ""
    property string pendingPage: ""
    readonly property var frequent: {
        const counts = visits;
        return PageRegistry.pages.filter(p => counts[p.id] > 0)
            .sort((a,b) => counts[b.id]-counts[a.id]).slice(0,8);
    }
    function visit(id: string): void {
        if (!id || id==="daily" || PageRegistry.indexOf(id)<0) return;
        if (!ready) { pendingPage=id; return; }
        if (!counting) return;
        visits=Object.assign({},visits,{[id]:Math.min(1000000,(visits[id] ?? 0)+1)});
        save();
    }
    function record(text: string): void {
        const value=text.trim();
        if (!ready || !remember || !value || value.length>96) return;
        recent=[value,...recent.filter(s=>s!==value)].slice(0,5);
        save();
    }
    function clear(): void {
        visits={};
        recent=[];
        save();
    }
    function save(): void {
        dirty=true;
        Qt.callLater(flush);
    }
    function flush(): void {
        if (!ready || !dirty || writing) return;
        dirty=false;
        writing=true;
        file.setText(JSON.stringify({counting,remember,visits,recent}));
    }
    function init(data): void {
        counting=data.counting!==false;
        remember=data.remember===true;
        const counts={};
        for (const p of PageRegistry.pages) {
            const count=data.visits?.[p.id];
            if (counting && Number.isInteger(count) && count>0) counts[p.id]=Math.min(count,1000000);
        }
        visits=counts;
        recent=remember && Array.isArray(data.recent)
            ? data.recent.filter(s=>typeof s==="string" && s.length>0 && s.length<=96).slice(0,5) : [];
        ready=true;
        if (pendingPage) visit(pendingPage);
        pendingPage="";
    }
    FileView {
        id:file
        path:Paths.state+"/settings-usage.json"
        printErrors:false
        atomicWrites:true
        blockWrites:false
        onLoaded:{
            try { root.init(JSON.parse(text())); }
            catch (_) { root.error=Tr.tr("Cannot read settings history"); }
        }
        onLoadFailed:reason=>{
            if (reason===FileViewError.FileNotFound) root.init({});
            else root.error=Tr.tr("Cannot read settings history");
        }
        onSaved:{root.writing=false;root.error="";Qt.callLater(root.flush);}
        onSaveFailed:{root.writing=false;root.error=Tr.tr("Cannot save settings history");}
    }
}
