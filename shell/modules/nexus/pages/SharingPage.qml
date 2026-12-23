pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "screen_share"
    title: Tr.tr("Screen capture & sharing")
    property string captureError:""
    readonly property Process capture:Process {
        onExited:(code,status)=>{if (code || status) root.captureError=Tr.tr("Could not open screen selection");}
    }
    function pick(action) {
        if (capture.running) return;
        captureError="";
        capture.command=["hics","shell","picker",action];
        capture.running=true;
    }
    property var portalInfo: ({})
    property DesktopBackend portalBackend: DesktopBackend {}
    function refreshPortals(): void { portalBackend.call("apps.portal-status", {}, value => portalInfo = value); }
    Component.onCompleted: { Recorder.refCount++; refreshPortals(); }
    Component.onDestruction: Recorder.refCount--
    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        CastPrivacyCard {}
        SettingsCard {
            collapsible: true
            expanded: DesktopIntegration.captureStreams.length > 0
            badge: DesktopIntegration.captureMonitorAvailable ? String(DesktopIntegration.captureStreams.length) : "—"
            title: Tr.tr("Video capture streams")
            icon: "screen_share"

            InfoRow {
                first: true
                last: true
                label: Tr.tr("Capture status")
                value: !DesktopIntegration.captureMonitorAvailable ? Tr.tr("PipeWire capture monitoring is unavailable") : DesktopIntegration.captureStreams.length ? Tr.tr("Applications currently have video capture streams") : Tr.tr("No video capture streams detected")
            }
            Repeater {
                model: DesktopIntegration.captureStreams
                InfoRow {
                    required property var modelData
                    first: true
                    last: true
                    label: modelData.application
                    value: (modelData.screen ? Tr.tr("Screen capture") : Tr.tr("Video capture (screen or camera)")) + " · " + modelData.state
                }
            }
        }
        SettingsCard {
            title: Tr.tr("Screen recording")
            icon: "videocam"

            ToggleRow {
                id: sound
                first: true
                text: Tr.tr("Record system audio")
            }
            RowButton {
                text: Tr.tr("Select recording region")
                icon: "crop"
                disabled: Recorder.busy
                onClicked: root.pick(sound.checked ? "recordAreaAudio" : "recordArea")
            }
            Repeater {
                model: DesktopIntegration.recordingSources
                RowButton {
                    required property var modelData
                    text: modelData.label
                    subtext: modelData.window ? Tr.tr("Records the current window rectangle, including anything covering it") : Tr.tr("Record this screen")
                    icon: modelData.window ? "window" : "monitor"
                    disabled: Recorder.busy
                    onClicked: Recorder.start(["-r", modelData.geometry, ...(sound.checked ? ["-s"] : [])])
                }
            }
            RowButton {
                visible: Recorder.busy
                text: Tr.tr("Stop recording")
                icon: "stop"
                last: true
                disabled: Recorder.controlBusy
                onClicked: Recorder.stop()
            }
            FeatureError {
                error: Recorder.lastError
            }
        }
        SettingsCard {
            objectName:"screenRecognition"
            title:Tr.tr("Screen recognition")
            icon:"document_scanner"
            description:Tr.tr("Text and QR recognition run locally. Search requires a separate choice after selection.")
            RowButton { text:Tr.tr("Circle to Search");icon:"image_search";disabled:root.capture.running;onClicked:root.pick("search") }
            ActionGrid {
                RowButton { Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr("Copy text from screen");icon:"text_snippet";disabled:root.capture.running;onClicked:root.pick("ocr") }
                RowButton { Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr("Copy QR code from screen");icon:"qr_code_scanner";disabled:root.capture.running;onClicked:root.pick("qr") }
            }
            FeatureError {error:root.captureError}
        }
        SettingsCard {
            title:Tr.tr("Microphone & camera privacy")
            icon:"shield"
            ToggleRow {first:true;last:true;text:Tr.tr("Mute all microphones");checked:Audio.privacyMuted;onToggled:Audio.setMicrophonePrivacy(checked)}
            ToggleRow {first:true;last:true;text:Tr.tr("Disable camera access through PipeWire");subtext:Tr.tr("Restarts WirePlumber and briefly interrupts audio. Applications using /dev/video directly are not blocked; use a hardware shutter for a global camera switch.");checked:DesktopConveniences.cameraBlocked;enabled:!DesktopConveniences.busy;onToggled:DesktopConveniences.setCameraBlocked(checked)}
            Repeater {model:Audio.microphoneStreams;InfoRow {required property var modelData;first:true;last:true;label:Audio.getStreamName(modelData);value:modelData.audio?.muted?Tr.tr("Microphone stream muted"):Tr.tr("Audio capture stream")}}
            FeatureError {error:DesktopConveniences.error}
        }
        SettingsCard {
            title: Tr.tr("Screen sharing")
            icon: "screen_share"
            InfoRow {
                first: true
                label: Tr.tr("Screen sharing")
                value: Tr.tr("Start sharing in your application. The desktop portal lets you select a screen or window and controls access.")
            }
            InfoRow {
                last: true
                label: Tr.tr("Desktop portal")
                value: DesktopIntegration.portalSourceTypes === 0 ? Tr.tr("Screen sharing portal is unavailable") : (DesktopIntegration.portalSourceTypes & 2) ? Tr.tr("Screen and window selection is supported") : Tr.tr("Screen selection is supported")
            }
        }
        SettingsCard {
            title: Tr.tr("Desktop portals"); icon: "hub"; collapsible: true; expanded: false
            description: Tr.tr("Shared system dialogs and permissions for files, links, capture, printing, secrets and background applications. Availability below means the interface is exported; a specific request can still depend on its backend and hardware.")
            RowButton {text: Tr.tr("Refresh portal capabilities"); icon: "refresh"; disabled: root.portalBackend.busy; onClicked: root.refreshPortals()}
            FeatureError {error: root.portalBackend.error || root.portalInfo.detail || ""}
            Repeater {model: root.portalInfo.capabilities ?? []; InfoRow {required property var modelData; label: modelData.id; value: modelData.available ? Tr.tr("Available") : Tr.tr("Unavailable")}}
            RowButton {text: Tr.tr("Manage application permissions"); icon: "apps"; onClicked: root.nState.openPage("apps")}
        }
    }
}
