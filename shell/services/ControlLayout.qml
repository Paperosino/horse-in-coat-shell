pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.I18n
import qs.utils

Singleton {
    id: root
    readonly property var blocks: ["identity","vitals","switches","volume","mixer","brightness","media","pluginCards","actions"]
    readonly property var parts: ({
        media:["mediaArtwork","mediaTrack","mediaTransport"],
        vitals:["cpu","temperature","memory","disk","gpu","network","battery","graph"],
        actions:["lock","suspend","hibernate","logout","reboot","shutdown"],
        switches:["wifi","bluetooth","ethernet","nightLight","keepAwake","mic","settings","gameMode","dnd","presentation","camera","vpn","homeFolder","screenshot"]
    })
    readonly property var locations:["right","top-left","top-center","top-right","center"]
    property var order: blocks.slice()
    property var hidden: []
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
        const known=blocks.concat(parts.vitals,parts.actions,parts.switches,parts.media).map(id=>canonical(id));
        const normalized=[...new Set(data.order.filter(id=>blocks.includes(id)))];
        for (const id of blocks) {
            if (normalized.includes(id)) continue;
            if (id==="identity") normalized.unshift(id);
            else normalized.push(id);
        }
        order=normalized;
        hidden=[...new Set(data.hidden.map(id=>canonical(id)).filter(id=>known.includes(id)))];
        gap=Number.isInteger(data.gap) ? Math.min(96,Math.max(0,data.gap)) : 12;
        position=locations.includes(data.position) ? data.position : "right";
    }
    function reset() {
        load({order:[],hidden:[]});
        save();
    }
    function save() {
        if (!ready) return;
        delay.restart();
    }
    Timer {
        id:delay
        interval:100
        onTriggered: file.setText(JSON.stringify({order:root.order,hidden:root.hidden,
            gap:root.gap,position:root.position})+"\n")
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
