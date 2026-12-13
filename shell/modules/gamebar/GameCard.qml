pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.services
import qs.components
import qs.components.controls
import qs.modules.nexus.common

Loader {
    id:root
    required property string kind
    required property ShellScreen screen
    required property var controller
    sourceComponent:({capture,performance,resources:resourceCard,tasks:files,media,voice,audio,gallery:files})[kind]

    Component {
        id:performance
        ColumnLayout {
            readonly property var monitor:Hypr.monitorFor(root.screen)?.lastIpcObject
            InfoRow {label:root.screen.name;value:parent.monitor ? parent.monitor.width+" × "+parent.monitor.height : "—"}
            InfoRow {label:Tr.tr("Refresh rate");value:parent.monitor?.refreshRate ? parent.monitor.refreshRate.toFixed(2)+" Hz" : "—"}
            ToggleRow {text:Tr.tr("Game mode");checked:GameMode.enabled;onToggled:GameMode.enabled=checked}
        }
    }
    Component {
        id:capture
        ColumnLayout {
            id:cap
            readonly property var client:Hypr.activeToplevel?.lastIpcObject
            Component.onCompleted:Recorder.refCount++
            Component.onDestruction:Recorder.refCount--
            RowButton {text:Tr.tr("Capture monitor");icon:"photo_camera";onClicked:root.controller.capture("monitor","")}
            RowButton {text:Tr.tr("Capture region");icon:"crop";onClicked:root.controller.capture("region","")}
            RowButton {
                text:Tr.tr("Capture active window")
                icon:"web_asset"
                disabled:!cap.client?.size || !cap.client?.at
                onClicked:root.controller.capture("window",cap.client.at.join(",")+" "+cap.client.size.join("x"))
            }
            RowButton {
                text:Recorder.running ? Tr.tr("Stop recording")+" · "+Math.floor(Recorder.elapsed/60)+":"+String(Math.floor(Recorder.elapsed%60)).padStart(2,"0") : Tr.tr("Record screen")
                icon:Recorder.running ? "stop" : "videocam"
                disabled:Recorder.controlBusy || (Recorder.busy && !Recorder.running)
                onClicked:Recorder.running ? Recorder.stop() : root.controller.capture("record","")
            }
            FeatureError {error:Recorder.lastError || Recorder.commandError}
        }
    }
    Component {
        id:resourceCard
        ColumnLayout {
            id:res
            property int tab:0
            ServiceRef {service:res.tab===1 ? null : ControlVitals}
            ServiceRef {service:res.tab===1 ? Gpu : null}
            RowLayout {
                Repeater {
                    model:["CPU","GPU",Tr.tr("Memory")]
                    TextButton {
                        required property int index
                        required property string modelData
                        text:modelData
                        isToggle:true
                        checked:res.tab===index
                        onClicked:res.tab=index
                    }
                }
            }
            InfoRow {
                label:res.tab===1 ? Gpu.name || "GPU" : res.tab===0 ? "CPU" : Tr.tr("Memory")
                readonly property var amount:res.tab===1 ? (Gpu.type!==GpuType.None && !Gpu.detecting ? Gpu.percentage : undefined)
                    : res.tab===0 ? ControlVitals.values.cpu : ControlVitals.values.memory
                value:Number.isFinite(amount) ? Math.round(amount*100)+"%" : Tr.tr("Unavailable")
            }
            InfoRow {
                visible:res.tab!==2 && Number.isFinite(temperature)
                readonly property var temperature:res.tab===1 ? (Gpu.temperatureAvailable ? Gpu.temperature : undefined) : ControlVitals.values.temperature
                label:Tr.tr("Temperature")
                value:visible ? Math.round(temperature)+" °C" : ""
            }
        }
    }
    Component {
        id:media
        ColumnLayout {
            StyledText {
                Layout.fillWidth:true
                text:Players.active?.trackTitle || Tr.tr("No media")
                textFormat:Text.PlainText
                elide:Text.ElideRight
            }
            RowLayout {
                Layout.alignment:Qt.AlignHCenter
                IconButton {icon:"skip_previous";enabled:!!Players.active?.canGoPrevious;onClicked:Players.active?.previous()}
                IconButton {icon:Players.active?.isPlaying ? "pause":"play_arrow";enabled:!!Players.active?.canTogglePlaying;onClicked:Players.active?.togglePlaying()}
                IconButton {icon:"skip_next";enabled:!!Players.active?.canGoNext;onClicked:Players.active?.next()}
            }
        }
    }
    component Level:RowLayout {
        id:level
        required property var node
        required property string title
        Layout.fillWidth:true
        SliderRow {
            Layout.minimumWidth:0
            icon:"volume_up"
            label:level.title
            value:level.node?.audio?.volume ?? 0
            to:GlobalConfig.services.maxVolume
            valueLabel:Math.round(value*100)+"%"
            onMoved:v=>{if(level.node?.ready && level.node.audio) level.node.audio.volume=v;}
        }
        IconButton {
            icon:level.node?.audio?.muted ? "volume_off":"volume_up"
            enabled:!!level.node?.audio && !(Audio.privacyMuted && level.node===Audio.source)
            Accessible.name:Tr.tr("Mute")
            onClicked:Audio.setStreamMuted(level.node,!level.node.audio.muted)
        }
    }
    Component {
        id:voice
        ColumnLayout {
            ToggleRow {text:Tr.tr("Mute all microphones");checked:Audio.privacyMuted;onToggled:Audio.setMicrophonePrivacy(checked)}
            Level {visible:!!Audio.source;node:Audio.source;title:Tr.tr("Microphone")}
        }
    }
    Component {
        id:audio
        ColumnLayout {
            Level {node:Audio.sink;title:Tr.tr("Volume")}
            Repeater {
                model:Audio.streams
                Level {required property var modelData;node:modelData;title:Audio.getStreamName(node)}
            }
        }
    }
    Component {
        id:files
        ColumnLayout {
            id:list
            readonly property bool tasks:root.kind==="tasks"
            property var rows:[]
            property string pending:""
            readonly property FeatureBackend backend:FeatureBackend {helper:"game_cards.py"}
            function refresh() {
                pending="";
                const clients=Hypr.toplevels.values.map(t=>t.lastIpcObject).filter(c=>c?.stableId && c.pid>1 && c.pid!==Quickshell.processId);
                const ids=[...new Set(clients.map(c=>c.pid))];
                backend.call([root.kind],tasks ? ids : null,result=>{
                    rows=(result.items ?? []).map(row=>{
                        if (!tasks) return row;
                        const group=clients.filter(c=>c.pid===row.pid);
                        const client=group[0];
                        return {name:(client.class || client.title)+" · "+row.cpu+"%",id:client.stableId,pid:row.pid,windows:group.map(c=>[c.stableId,c.address])};
                    });
                });
            }
            function act(row) {
                if (!tasks) {Qt.openUrlExternally(row.url);return;}
                const key=String(row.id);
                if (pending!==key) {pending=key;cancel.restart();return;}
                pending="";
                const targets=Hypr.toplevels.values.filter(t=>t.lastIpcObject?.pid===row.pid);
                const unchanged=targets.length===row.windows.length && targets.every(t=>{
                    const c=t.lastIpcObject;
                    return row.windows.some(([id,address])=>c.stableId===id && c.address===address);
                });
                if (!unchanged) {
                    backend.error=Tr.tr("Windows changed. Refresh the list.");
                    return;
                }
                for (const target of targets) Hypr.windowAction("close",target);
                refresh();
            }
            Timer {id:cancel;interval:4000;onTriggered:list.pending=""}
            Component.onCompleted:refresh()
            RowButton {text:list.backend.busy ? Tr.tr("Loading…") : Tr.tr("Refresh");icon:"refresh";disabled:list.backend.busy;onClicked:list.refresh()}
            FeatureError {error:list.backend.error}
            StyledText {visible:list.tasks;Layout.fillWidth:true;wrapMode:Text.Wrap;text:Tr.tr("CPU per core. Press twice to close all windows of this process.");font:Tokens.font.body.small}
            StyledText {visible:!list.rows.length && !list.backend.busy;text:Tr.tr("No items")}
            Repeater {
                model:list.rows
                RowButton {
                    required property var modelData
                    readonly property bool confirm:list.tasks && list.pending===String(modelData.id)
                    text:confirm ? Tr.tr("Close windows (%1)?").arg(modelData.windows.length) : modelData.name
                    subtext:confirm ? modelData.name : ""
                    icon:list.tasks ? "close" : "open_in_new"
                    disabled:list.backend.busy
                    onClicked:list.act(modelData)
                }
            }
        }
    }
}
