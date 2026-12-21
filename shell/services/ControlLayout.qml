pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.I18n
import Hyprstack.Services
import Hyprstack.Config
import qs.utils

Singleton {
    id: root
    readonly property var blocks: ["vitals","switches","brightness","volume","mixer","recorder","media","pluginCards","identity","actions"]
    readonly property var parts: ({
        media:["mediaArtwork","mediaTrack","mediaTransport"],
        vitals:["cpu","temperature","memory","disk","gpu","network","battery","graph"],
        actions:["lock","suspend","hibernate","logout","reboot","shutdown"],
        switches:["wifi","ethernet","bluetooth","keepAwake","nightLight","dnd","gameMode","mic","camera","vpn","presentation","screenshot","draw","clipboard","homeFolder","settings"]
    })
    readonly property var locations:["right","top-left","top-center","top-right","center"]
    readonly property color primary: Colours.palette.m3primary
    readonly property color positive: GlobalConfig.appearance.highContrast ? Colours.palette.m3secondary : Colours.palette.m3success
    readonly property color positiveInk: GlobalConfig.appearance.highContrast ? Colours.palette.m3onSecondary : Colours.palette.m3onSuccess
    readonly property color warm: Colours.palette.m3tertiary
    readonly property color panel: Colours.palette.m3surfaceContainerLow
    readonly property color raised: Colours.palette.m3surfaceContainerHigh
    property var order: blocks.slice()
    property var hidden: ["panelSettings"]
    property var tiles: parts.switches.slice()
    property var sizes: ({})
    property var pluginOrder: []
    property var disabledPlugins: []
    property string density: "normal"
    readonly property real unit: density === "compact" ? 0.84 : density === "spacious" ? 1.16 : 1
    readonly property var installedPanels: Plugins.enabled.filter(p=>!!p.entryPoints?.panel).map(p=>p.id)
    readonly property var panels: ordered(pluginOrder,installedPanels)
    property var reports: ({})
    function ordered(list, allowed) {
        return [...new Set([...(Array.isArray(list) ? list : []), ...allowed].filter(id=>allowed.includes(id)))];
    }
    function resized(key) {
        return sizes[key] ?? (["wifi","bluetooth","ethernet"].includes(key) ? "2x1" : "1x1");
    }
    function resize(key, size) {
        if (!tiles.includes(key) || !["1x1","2x1","2x2"].includes(size)) return;
        sizes=Object.assign({},sizes,{[key]:size});
        save();
    }
    function moveTile(key, target) {
        if (!tiles.includes(key)) return;
        const list=tiles.filter(k=>k!==key);
        list.splice(Math.max(0,Math.min(target,list.length)),0,key);
        tiles=list;
        save();
    }
    function movePlugin(key, offset) {
        const list=panels.slice(), i=list.indexOf(key);
        if(i<0 || i+offset<0 || i+offset>=list.length) return;
        list.splice(i,1);list.splice(i+offset,0,key);
        pluginOrder=list;
        save();
    }
    function isApp(key) { return typeof key==="string" && /^app:[a-zA-Z0-9_.-]{1,180}$/.test(key); }
    function pin(id) {
        const key="app:"+id;
        if (!isApp(key) || !ApplicationCatalogue.byId(id) || tiles.includes(key) || tiles.length>=64) return;
        tiles=[...tiles,key];
        save();
    }
    function unpin(key) {
        if (!isApp(key)) return;
        const remaining=Object.assign({},reports);delete remaining[key];reports=remaining;
        tiles=tiles.filter(k=>k!==key);
        hidden=hidden.filter(k=>k!==key);
        const next=Object.assign({},sizes);delete next[key];sizes=next;
        save();
    }
    // Only passive state crosses IPC. Labels, launch targets and desktop
    // actions are resolved from the user's installed application catalogue.
    function publish(id, payload) {
        const key="app:"+id;
        if (!isApp(key) || !tiles.includes(key) || !ApplicationCatalogue.byId(id)) return "not-pinned";
        if (payload.length>1024) return "invalid";
        let record;
        try {record=JSON.parse(payload);} catch (_) {return "invalid";}
        if (record!==null && (typeof record!=="object" || Array.isArray(record)
            || Object.keys(record).some(k=>!["text","progress"].includes(k))
            || typeof record.text!=="string" || record.text.length>96
            || (record.progress!==undefined && (!Number.isFinite(record.progress) || record.progress<0 || record.progress>1)))) return "invalid";
        const next=Object.assign({},reports);
        if(record===null) delete next[key];
        else next[key]={text:record.text,progress:record.progress,until:Date.now()+300000};
        reports=next;
        return "ok";
    }
    Timer {
        running:Object.keys(root.reports).length>0
        interval:30000
        repeat:true
        onTriggered: root.pruneReports()
    }
    Connections {
        target: SessionManager
        function onResumed(): void { root.pruneReports(); }
    }
    function pruneReports(): void {
        const now = Date.now();
        const expired = Object.keys(reports).filter(key => reports[key].until <= now);
        if (!expired.length) return;
        const next = Object.assign({}, reports);
        for (const key of expired) delete next[key];
        reports = next;
    }
    function snapshot() {
        return {order,hidden,gap,position,tiles,sizes,density,pluginOrder,disabledPlugins};
    }
    property int gap: 12
    property string position: "right"
    property bool ready:false
    property string error:""
    readonly property var aliases: ({temperature:"cpuTemperature",graph:"liveGraph",suspend:"sleep",
        reboot:"restart",shutdown:"powerOff",dnd:"doNotDisturb",mic:"micMute",gameMode:"gamingMode",settings:"panelSettings"})
    function canonical(key) {return typeof key==="string" && Object.prototype.hasOwnProperty.call(aliases,key) ? aliases[key] : key;}
    function shown(key) {return !hidden.includes(canonical(key));}
    function flip(key) {
        key=canonical(key);
        hidden=shown(key) ? hidden.concat([key]) : hidden.filter(v=>v!==key);
        save();
    }
    function move(key, target) {
        if (!order.includes(key)) return;
        const next=order.filter(v=>v!==key);
        next.splice(Math.max(0,Math.min(target,next.length)),0,key);
        order=next;
        save();
    }
    function load(data) {
        const source=Array.isArray(data.tiles) ? data.tiles.slice(0,64) : [];
        tiles=ordered(source,parts.switches.concat(source.filter(k=>isApp(k)).slice(0,48)));
        const clean={};
        for (const key of tiles) if (["1x1","2x1","2x2"].includes(data.sizes?.[key])) clean[key]=data.sizes[key];
        sizes=clean;
        density=["compact","normal","spacious"].includes(data.density) ? data.density : "normal";
        const strings=list=>Array.isArray(list) ? [...new Set(list.filter(v=>typeof v==="string"))].slice(0,256) : [];
        pluginOrder=strings(data.pluginOrder);
        disabledPlugins=strings(data.disabledPlugins);
        const known=blocks.concat(parts.vitals,parts.actions,tiles,parts.media).map(id=>canonical(id));
        const normalized=[...new Set(data.order.filter(id=>blocks.includes(id)))];
        for (const id of blocks) {
            if (normalized.includes(id)) continue;
            normalized.push(id);
        }
        order=normalized;
        hidden=[...new Set(data.hidden.map(id=>canonical(id)).filter(id=>known.includes(id)))];
        gap=Number.isInteger(data.gap) ? Math.min(96,Math.max(0,data.gap)) : 12;
        position=locations.includes(data.position) ? data.position : "right";
    }
    function reset() {
        load({order:[],hidden:["panelSettings"]});
        save();
    }
    function save() {
        if (!ready) return;
        delay.restart();
    }
    Timer {
        id:delay
        interval:100
        onTriggered: file.setText(JSON.stringify(root.snapshot())+"\n")
    }
    FileView {
        id:file
        path:Paths.config+"/control-center.json"
        atomicWrites:true
        blockWrites:false
        printErrors:false
        onLoaded: {
            try {
                const value=JSON.parse(text());
                if (!Array.isArray(value.order) || !Array.isArray(value.hidden)) throw Error();
                root.load(value);
                root.ready=true;
            } catch (_) {root.error=Tr.tr("Cannot read control-center.json");}
        }
        onLoadFailed: err=>{
            root.ready=err===FileViewError.FileNotFound;
            if (!root.ready) root.error=Tr.tr("Cannot read control-center.json");
        }
        onSaveFailed: root.error=Tr.tr("Cannot save control center layout")
        onSaved: root.error=""
    }
}
