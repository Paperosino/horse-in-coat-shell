pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.I18n
import qs.utils

Singleton {
    id: root
    readonly property var presets: [
        {label:"Flat", gains:[0,0,0,0,0,0,0,0,0,0]},
        {label:"Bass", gains:[5,5,4,2,0,0,0,0,0,0]},
        {label:"Treble", gains:[0,0,0,0,0,0,1,3,4,5]},
        {label:"Vocal", gains:[-3,-2,-1,0,2,3,3,2,0,-1]},
        {label:"Pop", gains:[-1,1,2,3,2,0,-1,1,2,3]},
        {label:"Rock", gains:[4,3,1,-1,-2,0,2,3,4,4]},
        {label:"Jazz", gains:[3,2,1,2,-1,-1,0,1,2,3]},
        {label:"Classical", gains:[3,2,1,0,-1,-1,0,1,2,2]}
    ]
    readonly property var bands: [31,63,125,250,500,1000,2000,4000,8000,16000]
    property var gains: presets[0].gains.slice()
    property bool requested: false
    property bool bypass: false
    property bool ready: false
    property bool writing: false
    property bool dirty: false
    property bool switchPending: false
    property string error: ""
    readonly property int preset: presets.findIndex(p => p.gains.every((n,i) => n===root.gains[i]))
    readonly property bool switching: switchPending || service.running
    readonly property string status: switching ? Tr.tr("Applying…") :
        !requested ? Tr.tr("Off") : !Audio.equalizerRunning ? Tr.tr("Waiting for audio service") :
        bypass ? Tr.tr("Bypassed") : Tr.tr("On")

    function save(): void {
        if (!ready || writing || !dirty) return;
        dirty=false;
        writing=true;
        file.setText(JSON.stringify({enabled:requested,bypass,gains})+"\n");
    }
    function setEnabled(value: bool): void {
        if (switching || !ready) return;
        if (requested===value) {
            error="";
            deadline.restart();
            service.running=true;
            return;
        }
        requested=value;
        error="";
        switchPending=true;
        dirty=true;
        save();
    }
    function setBand(index: int, value: real): void {
        const next=gains.slice();
        next[index]=Math.max(-12,Math.min(12,Math.round(value*2)/2));
        if (next[index]===gains[index]) return;
        gains=next;
        dirty=true;
        if (!flush.running) flush.start();
    }
    function selectPreset(index: int): void {
        if (!presets[index]) return;
        gains=presets[index].gains.slice();
        dirty=true;
        save();
    }
    function setBypass(value: bool): void {
        bypass=value;
        dirty=true;
        save();
    }
    function fail(): void {
        switchPending=false;
        error=Tr.tr("Equalizer unavailable. Check PipeWire and WirePlumber.");
    }
    Timer { id:flush; interval:55; onTriggered:root.save() }
    Timer {
        interval: 9000
        running: root.requested && root.ready && !root.switching && !Audio.equalizerRunning
        onTriggered: root.fail()
    }
    Process {
        id: service
        command: ["systemctl","--user",root.requested ? "restart" : "stop","hics-equalizer.service"]
        onExited: (code,status) => {
            deadline.stop();
            root.switchPending=false;
            if (code || status) root.fail();
        }
    }
    Timer {
        id:deadline
        interval:10000
        onTriggered: {
            if (service.running) service.running=false;
            root.fail();
        }
    }
    FileView {
        id:file
        path: Paths.config + "/equalizer.json"
        watchChanges:true
        atomicWrites:true
        blockWrites:false
        printErrors:false
        onFileChanged: if (!root.writing && !root.dirty) reload()
        onLoaded: {
            if (root.writing || root.dirty) return;
            try {
                const raw=text();
                if (raw.length>16384) throw Error();
                const data=JSON.parse(raw);
                if (typeof data.enabled!=="boolean" || typeof data.bypass!=="boolean" ||
                    !Array.isArray(data.gains) || data.gains.length!==10 ||
                    !data.gains.every(n=>Number.isFinite(n) && n>=-12 && n<=12)) throw Error();
                root.requested=data.enabled;
                root.bypass=data.bypass;
                root.gains=data.gains;
                root.ready=true;
            } catch (_) {
                root.ready=false;
                root.error=Tr.tr("Cannot read equalizer.json. The file was preserved.");
            }
        }
        onLoadFailed: err => {
            if (err===FileViewError.FileNotFound) {
                root.requested=false;
                root.bypass=false;
                root.gains=root.presets[0].gains.slice();
                root.ready=true;
            } else {
                root.ready=false;
                root.error=Tr.tr("Cannot read equalizer.json. The file was preserved.");
            }
        }
        onSaved: {
            root.writing=false;
            if (root.dirty) { Qt.callLater(root.save); return; }
            if (root.switchPending && !service.running) {
                deadline.restart();
                service.running=true;
            }
        }
        onSaveFailed: {
            root.writing=false;
            root.dirty=false;
            root.switchPending=false;
            root.error=Tr.tr("Unable to save equalizer settings");
            reload();
        }
    }
}
