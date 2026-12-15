pragma ComponentBehavior: Bound
import QtQuick
import qs.components
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.services
import Hyprstack.I18n
import Hyprstack.Services

Item {
    id: root
    required property var options
    property var lastSound: ({})
    property var variants: ({})
    Binding { target: ShellState; property: "audibleButtons"; value: !!root.options.click && !root.options.globalClick }
    readonly property bool suppressed: ShellState.privateInput || Notifs.dnd || Presentation.active || Recorder.running || NotificationPolicy.paused
    onSuppressedChanged: if (suppressed) { player.stop(); ticksPlayer.stop(); }


    readonly property string signature: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? ""
    readonly property bool keys: !!options.globalKey
    readonly property bool buttons: !!options.globalClick
    readonly property bool globalFeedback: (keys || buttons) && !suppressed && !Notifs.hasFullscreen()
    property bool feedbackConnected: false
    Timer {
        interval: 3000
        running: root.globalFeedback && !root.feedbackConnected
        onTriggered: Notifs.lastError = Tr.tr("Global sounds need an updated hics session. Sign out and back in.")
    }
    onKeysChanged: Qt.callLater(syncFeedback)
    onButtonsChanged: Qt.callLater(syncFeedback)
    function syncFeedback(): void {
        if (!ticks.active || !globalFeedback) return;
        Hypr.extras.message("eval if hl.plugin.hyprbars and hl.plugin.hyprbars.sound_feedback then hl.plugin.hyprbars.sound_feedback(" + keys + "," + buttons + ") end");
    }
    Connections {
        target: Hypr
        function onConfigReloaded() { Qt.callLater(root.syncFeedback); }
    }
    SocketServer {
        id: ticks
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + root.signature + "/hics-tick"
        active: root.globalFeedback && /^[a-zA-Z0-9_-]+$/.test(root.signature)
        onActiveStatusChanged: {
            if (active) Qt.callLater(root.syncFeedback);
            else root.feedbackConnected = false;
        }
        handler: Socket {
            onConnectedChanged: root.feedbackConnected = connected
            parser: SplitParser {
                onRead: line => {
                    if (line === "k") root.play("globalKey");
                    else if (line === "b") root.play("globalClick");
                }
            }
        }
    }

    IpcHandler {
        target: "installerSounds"
        function notify(stage:string): void {
            const event=({start:"installStart",done:"installDone",fail:"installFail"})[stage];
            if (typeof event!=="string") return;
            if (startup.running) root.pendingInstall=event;
            else root.play(event);
        }
    }
    property string pendingInstall: ""
    function play(event: string): void {
        if (startup.running || suppressed || !options[event]) return;
        const today = new Date();
        const hour = today.getHours();
        const start = options.quietStart, end = options.quietEnd;
        if (options.quiet && (start < end ? hour >= start && hour < end : hour >= start || hour < end)) return;
        if (event === "globalKey" || event === "globalClick") {
            if (!globalFeedback) return;
        } else if (event !== "volume" && event !== "capture" && Notifs.hasFullscreen()) return;
        const elapsed = today.getTime() - (lastSound[event] ?? 0);
        if (elapsed >= 0 && elapsed < (event === "globalKey" ? 25 : event === "click" || event === "globalClick" ? 45 : 140)) return;
        const paths = DesktopFeedback.soundFile(options, event).split("|").slice(0,16);
        const index = (variants[event] ?? (event.startsWith("install") ? Math.floor(Math.random()*paths.length) : 0)) % paths.length;
        const path = paths[index].trim();
        variants[event] = index + 1;
        if (typeof path !== "string" || !path.startsWith("/") || !/\.(ogg|oga|wav|flac|mp3)$/i.test(path)) {
            Notifs.lastError = Tr.tr("Select a local audio file");
            return;
        }
        lastSound[event] = today.getTime();
        const cue = ["globalKey", "globalClick", "click", "volume"].includes(event) ? ticksPlayer : player;
        cue.play(path, options[event + "Volume"]);
    }

    Timer {
        id: startup
        interval: 1500
        running: true
        onTriggered: if (root.pendingInstall) {
            root.play(root.pendingInstall);
            root.pendingInstall="";
        } else if (ShellState.greetingPending) {
            ShellState.greetingPending = false;
            root.play("login");
        }
    }
    Connections {
        target: ShellState
        function onButtonReleased() { root.play("click"); }
    }
    Connections {
        target: SessionManager
        function onResumed() { usbBurst.stop(); afterResume.restart(); root.play("resume"); }
    }
    Timer { id: afterResume; interval: 3000 }
    Timer {
        id: usbBurst
        interval: 300
        property bool added
        onTriggered: if (!afterResume.running) root.play(added ? "usbIn" : "usbOut")
    }
    Loader {
        active: !!root.options.usbIn || !!root.options.usbOut
        sourceComponent: UsbEvents {
            onChanged: connected => {
                if (afterResume.running || startup.running) return;
                usbBurst.added = connected;
                usbBurst.restart();
            }
        }
    }
    CuePlayer { id: player; onErrorChanged: if (error) Notifs.lastError = error }
    CuePlayer { id: ticksPlayer; onErrorChanged: if (error) Notifs.lastError = error }
    readonly property int connectedCount: options.btConnected || options.btDisconnected
        ? Bluetooth.devices.values.filter(d => d.connected).length : 0
    property int previousCount: -1
    onConnectedCountChanged: {
        if (previousCount >= 0)
            play(connectedCount > previousCount ? "btConnected" : "btDisconnected");
        previousCount = connectedCount;
    }
    Component.onCompleted: previousCount = connectedCount

    Connections {
        target: UPower.displayDevice
        property real previous: -1
        function onPercentageChanged(): void {
            const device = UPower.displayDevice;
            const value = device.percentage;
            if (device.ready && !UPower.onBattery && previous > 0 && previous < 1 && value >= 1)
                root.play("batteryFull");
            previous = device.ready ? value : -1;
        }
    }
    Connections {
        target: Recorder
        function onRunningChanged(): void {
            if (!Recorder.running) Qt.callLater(() => root.play("recordDone"));
        }
    }
    Connections {
        target: ShellState
        function onSessionUnlocked(): void { root.play("unlock"); }
        function onBatteryWarning(): void { root.play("batteryLow"); }
        function onDesktopTrashed(): void { root.play("trash"); }
    }
    Connections {
        target: root.options.jobDone || root.options.jobFailed ? DesktopJobs : null
        property var activeJobs: new Set()
        function onChanged(): void {
            const active = new Set();
            let success = false, failure = false;
            for (const job of DesktopJobs.jobs) {
                if (!job.finished) active.add(job.id);
                else if (activeJobs.has(job.id)) {
                    if (job.phase === "completed") success = true;
                    if (job.phase === "failed" || job.phase === "interrupted") failure = true;
                }
            }
            activeJobs = active;
            if (failure) root.play("jobFailed");
            else if (success) root.play("jobDone");
        }
    }
    Connections {
        target: Audio
        function onMutedChanged() { root.play(Audio.muted ? "mute" : "unmute"); }
        function onSinkChanged() { if (Audio.sink) root.play("audioOutput"); }
        function onSourceChanged() { if (Audio.source) root.play("audioInput"); }
        function onVolumeChanged() { if (!Audio.muted) root.play("volume"); }
        function onSourceMutedChanged() { root.play("microphone"); }
    }
    Connections {
        target: UPower
        function onOnBatteryChanged() { root.play(UPower.onBattery ? "unplug" : "plug"); }
    }
    Connections {
        target: Notifs
        function onPopupArrived(urgent: bool) { root.play(urgent && root.options.critical ? "critical" : "message"); }
        function onScreenshotTaken() { root.play("capture"); }
    }
    Connections {
        target: root.options.netOn || root.options.netOff || root.options.wifiOn || root.options.wifiOff ? Nmcli : null
        function onIsConnectedChanged() { root.play(Nmcli.isConnected ? "netOn" : "netOff"); }
        function onWifiEnabledChanged() { root.play(Nmcli.wifiEnabled ? "wifiOn" : "wifiOff"); }
    }
    Connections {
        target: root.options.btOn || root.options.btOff ? Bluetooth.defaultAdapter : null
        function onEnabledChanged() { root.play(Bluetooth.defaultAdapter?.enabled ? "btOn" : "btOff"); }
    }
    Connections {
        target: root.options.wallpaper ? Wallpapers : null
        function onActualCurrentChanged() { if (Wallpapers.actualCurrent) root.play("wallpaper"); }
    }
    Connections {
        target: root.options.overviewOpen || root.options.overviewClose ? Overview : null
        function onActiveChanged() { root.play(Overview.active ? "overviewOpen" : "overviewClose"); }
    }
    readonly property list<string> compositorEvents: ["openwindow","closewindow","movewindow","workspace",
        "createworkspace","destroyworkspace","moveworkspace","monitoradded","monitorremoved","focusedmon",
        "activelayout","activespecial"].filter(name => !!options[name])
    Connections {
        target: root.compositorEvents.length ? Hyprland : null
        function onRawEvent(event: HyprlandEvent): void {
            if (root.compositorEvents.includes(event.name)) root.play(event.name);
        }
    }
    readonly property bool watchPanels: options.dashboardTab || ["session","launcher","dashboard","utilities","sidebar","clipboard"]
        .some(name => options[name+"Open"] || options[name+"Close"])
    Connections {
        readonly property var panelState: root.watchPanels ? ShellState.forActive() : null
        target: panelState
        function onSessionChanged() { root.play(panelState.session ? "sessionOpen" : "sessionClose"); }
        function onLauncherChanged() { root.play(panelState.launcher ? "launcherOpen" : "launcherClose"); }
        function onDashboardChanged() { root.play(panelState.dashboard ? "dashboardOpen" : "dashboardClose"); }
        function onDashboardTabChanged() { if (panelState.dashboard) root.play("dashboardTab"); }
        function onUtilitiesChanged() { root.play(panelState.utilities ? "utilitiesOpen" : "utilitiesClose"); }
        function onSidebarChanged() { root.play(panelState.sidebar ? "sidebarOpen" : "sidebarClose"); }
        function onClipboardChanged() { root.play(panelState.clipboard ? "clipboardOpen" : "clipboardClose"); }
    }
}
