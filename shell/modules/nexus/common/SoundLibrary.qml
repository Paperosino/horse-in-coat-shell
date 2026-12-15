pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Quickshell.Io
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

ColumnLayout {
    id: root
    required property var choices
    required property string eventKey
    signal choose(string key)
    signal copyFrom(string key)
    readonly property var options: DesktopFeedback.sounds
    readonly property string fileKey: eventKey + "File"
    readonly property string volumeKey: eventKey + "Volume"
    readonly property bool custom: options[fileKey] !== DesktopFeedback.defaults[fileKey]
    readonly property string path: DesktopFeedback.soundFile(options, eventKey)
    readonly property bool fallback: !custom && options.scheme !== "freedesktop" && !options.schemeFiles?.[eventKey]
    property list<MenuItem> themes
    property list<MenuItem> events
    property list<MenuItem> categories
    property int category: 0
    property string failure
    property int variant: 0
    readonly property var groups: [
        [Tr.tr("Notifications and actions"), "message critical capture recordDone trash jobDone jobFailed installStart installDone installFail"],
        [Tr.tr("Audio and input"), "volume mute unmute microphone audioOutput audioInput click globalKey globalClick activelayout"],
        [Tr.tr("Power and session"), "login unlock resume plug unplug batteryLow batteryFull"],
        [Tr.tr("Connections and devices"), "usbIn usbOut btOn btOff btConnected btDisconnected netOn netOff wifiOn wifiOff monitoradded monitorremoved"],
        [Tr.tr("Panels and menus"), "sessionOpen sessionClose launcherOpen launcherClose dashboardOpen dashboardClose dashboardTab utilitiesOpen utilitiesClose sidebarOpen sidebarClose clipboardOpen clipboardClose"],
        [Tr.tr("Windows and workspaces"), "overviewOpen overviewClose openwindow closewindow movewindow workspace createworkspace destroyworkspace moveworkspace focusedmon activespecial wallpaper"]
    ]
    Layout.fillWidth: true
    spacing: Tokens.spacing.small
    Component { id: option; MenuItem {} }
    Component.onCompleted: {
        events = choices.map(item => option.createObject(root, {text:Tr.tr(item.label), value:item.value}));
        categories = groups.map((group,i) => option.createObject(root,{text:group[0],value:i}));
        category = Math.max(0, groups.findIndex(group => group[1].split(" ").includes(eventKey)));
        request("list", "");
    }
    function applyTheme(theme: var): void {
        preview.stop();
        DesktopFeedback.update("sounds", {scheme:theme.id, schemeName:theme.name, schemeFiles:theme.files});
    }
    function request(operation: string, file: string): void {
        if (worker.running) return;
        failure = "";
        worker.key = fileKey;
        worker.command = ["python3", Paths.toLocalFile(Qt.resolvedUrl("../../../assets/sound_themes.py")), operation, file];
        worker.running = true;
    }
    function receive(data: var): void {
        if (data.clip) {
            DesktopFeedback.update("sounds", {[worker.key]:data.clip});
        } else if (data.themes) {
            const old = [...themes];
            themes = data.themes.map(t => option.createObject(root,{text:t.name,value:t}));
            for (const item of old) item.destroy();
            const imported = data.themes.find(t => t.id === data.selected);
            if (imported) applyTheme(imported);
        } else if (data.error === "limit") failure = Tr.tr("The library already contains 24 imported themes.");
        else if (data.error === "clips") failure = Tr.tr("The library already contains 256 custom clips.")
        else if (data.error === "empty") failure = Tr.tr("No matching sound events in this theme.");
        else if (data.error === "index" || data.error === "archive") failure = Tr.tr("Choose an index.theme file or a ZIP with one sound theme.");
        else failure = Tr.tr("Cannot read sound. Use a valid local audio file up to 8 MiB.");
    }

    Process {
        id: worker
        property string key
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.receive(JSON.parse(text)); }
                catch (_) { root.failure = Tr.tr("Could not load the sound library"); }
            }
        }
        onRunningChanged: if (running) deadline.restart(); else deadline.stop()
    }
    Timer {
        id: deadline
        interval: 45000
        onTriggered: { worker.running = false; root.failure = Tr.tr("Could not load the sound library"); }
    }
    Dialogs.FileDialog {
        id: importer
        title: Tr.tr("Import sound theme")
        nameFilters: ["FreeDesktop (index.theme *.theme *.zip)"]
        onAccepted: root.request("import", Paths.toLocalFile(selectedFile))
    }
    Dialogs.FileDialog {
        id: replacement
        title: Tr.tr("Replace sound")
        nameFilters: ["Audio (*.ogg *.oga *.wav *.flac *.mp3)"]
        onAccepted: root.request("clip", Paths.toLocalFile(selectedFile))
    }
    CuePlayer { id: preview }
    onPathChanged: { if (preview) preview.stop(); variant = 0; }
    SettingsCard {
        title: Tr.tr("Sound theme")
        icon: "library_music"
        SelectRow {
            label: Tr.tr("Sound scheme")
            subtext: Tr.tr("Your replacements and volume levels are kept.")
            menuItems: root.themes
            active: root.themes.find(item => item.value.id === root.options.scheme) ?? null
            fallbackText: root.options.schemeName ?? "FreeDesktop"
            updateActiveOnSelection: false
            onSelected: item => root.applyTheme(item.value)
        }
        RowButton {
            icon: "file_upload"
            text: worker.running ? Tr.tr("Loading sounds…") : Tr.tr("Import sound theme")
            subtext: Tr.tr("FreeDesktop · index.theme / ZIP")
            disabled: worker.running
            onClicked: importer.open()
        }
        RowButton {
            icon: "notifications_active"
            text: Tr.tr("Enable core sounds")
            subtext: Tr.tr("Devices, power, network, notifications and operations")
            disabled: DesktopFeedback.basicEvents.every(key => !!root.options[key])
            onClicked: DesktopFeedback.update("sounds", DesktopFeedback.withBasicEvents({}))
        }
        FeatureError { error: root.failure }
    }
    SettingsCard {
        title: Tr.tr("Sound event")
        icon: "tune"
        SelectRow {
            label: Tr.tr("Category")
            menuItems: root.categories
            active: root.categories[root.category] ?? null
            updateActiveOnSelection: false
            onSelected: item => {
                root.category = item.value;
                root.choose(root.groups[item.value][1].split(" ")[0]);
            }
        }
        SelectRow {
            label: Tr.tr("Sound event")
            menuItems: root.events.filter(item => root.groups[root.category][1].split(" ").includes(item.value))
            active: root.events.find(item => item.value === root.eventKey) ?? null
            updateActiveOnSelection: false
            onSelected: item => root.choose(item.value)
        }
        ToggleRow {
            text: Tr.tr("Play for this event")
            checked: !!root.options[root.eventKey]
            onToggled: DesktopFeedback.update("sounds", {[root.eventKey]:checked})
        }
        SliderRow {
            label: Tr.tr("Volume")
            icon: "volume_up"
            value: (root.options[root.volumeKey] ?? 0) / 100
            valueLabel: Math.round(value * 100) + "%"
            onMoved: v => DesktopFeedback.update("sounds", {[root.volumeKey]:Math.round(v * 100)})
        }
        RowButton {
            objectName: "soundPreview"
            icon: preview.playing ? "stop" : "play_arrow"
            text: preview.playing ? Tr.tr("Stop preview") : Tr.tr("Preview sound")
            subtext: (root.custom ? Tr.tr("Custom sound") : root.fallback ? "FreeDesktop" : root.options.schemeName)
                + " · " + (preview.sinkLabel || Tr.tr("Default output"))
            onClicked: {
                if (preview.playing) { preview.stop(); return; }
                const paths = root.path.split("|").slice(0, 16);
                preview.play(paths[root.variant % paths.length].trim(), root.options[root.volumeKey]);
                root.variant++;
            }
        }
        FeatureError { error: preview.error }
        RowButton {
            icon: "audio_file"
            text: Tr.tr("Replace sound")
            subtext: Tr.tr("OGG, WAV, FLAC, MP3 · first 4 seconds")
            disabled: worker.running
            onClicked: replacement.open()
        }
        RowButton {
            visible: root.custom
            icon: "restart_alt"
            text: Tr.tr("Restore theme sound")
            onClicked: DesktopFeedback.update("sounds", {[root.fileKey]:DesktopFeedback.defaults[root.fileKey]})
        }
        SelectRow {
            label: Tr.tr("Copy sound from")
            menuItems: root.events.filter(item => item.value !== root.eventKey)
            active: null
            fallbackText: Tr.tr("Choose an event")
            updateActiveOnSelection: false
            onSelected: item => root.copyFrom(item.value)
        }
    }
}
