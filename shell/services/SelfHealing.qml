pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Hyprstack
import Hyprstack.I18n
import Hyprstack.Services
import qs.components

Singleton {
    id: root
    property var rules: ({})
    property var status: ({})
    property var crashes: []
    property string trialScope: "both"
    readonly property var scopes: ({
        normal: Tr.tr("Normal launch"), qml: Tr.tr("QML cache only"),
        graphics: Tr.tr("Graphics cache only"), both: Tr.tr("Both caches")
    })
    readonly property var phases: ({
        prepare: Tr.tr("Session preparation"), loading: Tr.tr("Before the readiness check"),
        ready: Tr.tr("After the readiness check"), unhealthy: Tr.tr("No readiness response"),
        safe: Tr.tr("Safe mode")
    })
    property bool trialPending: false
    property var history: []
    property string pending: ""
    property var beforeSleep: null
    property var lastProfile: null
    property bool sleeping: false
    property double dnsPending: 0
    property bool refreshPending: false
    property bool locked: true
    readonly property bool busy: worker.busy
    readonly property string error: worker.error
    readonly property var audioUnits: ["pipewire.service","wireplumber.service","pipewire-pulse.service","hics-equalizer.service"]
    readonly property var portalUnits: ["xdg-desktop-portal.service","xdg-desktop-portal-hyprland.service","xdg-desktop-portal-gtk.service"]
    readonly property var desktopUnits: ["hics-desktop.service","hics-displays.service","hics-configuration.service","hics-palette-bridge.service"]
    function label(key: string): string { return labels[key] ?? key; }
    function explain(event: var): string {
        if (event.state === "fixed") return details[event.rule] ?? Tr.tr("The failed service was started and its active state was verified.");
        const scope = event.scope && event.scope !== "normal" ? scopes[event.scope] + " · " : "";
        return scope + (states[event.state] ?? event.state) + (event.reason ? " · " + event.reason : "");
    }
    readonly property var labels: ({
        startup: Tr.tr("Trial launch without disk caches"),
        associations: Tr.tr("Use the next saved application if the default is missing"),
        network: Tr.tr("Restore Wi-Fi or Ethernet after connection loss or sleep"),
        bluetooth: Tr.tr("Reconnect trusted Bluetooth devices after sleep"),
        dns: Tr.tr("Clear the DNS cache after a lookup failure"),
        autostart: Tr.tr("Broken autostart entries"),
        shortcuts: Tr.tr("Application shortcuts"),
        directories: Tr.tr("Missing private folders"),
        gtk: Tr.tr("Generated GTK styles"),
        qt: Tr.tr("Generated Qt palettes"),
        fonts: Tr.tr("Personal font cache"),
        icons: Tr.tr("Icon theme caches"),
        mime: Tr.tr("Application MIME index"),
        cursor: Tr.tr("Synchronize the saved cursor across GTK, Wayland and X11"),
        environment: Tr.tr("Restore session variables and Qt scaling for new applications"),
        json: Tr.tr("Recover damaged settings from checkpoints"),
        monitors: Tr.tr("Enable a remaining screen after disconnection"),
        widgets: Tr.tr("Refresh audio, network and window widgets after sleep"),
        bindings: Tr.tr("Restore missing shortcuts on unoccupied keys")
    })
    readonly property var details: ({
        associations: Tr.tr("The missing default was replaced with the next compatible application in your list."),
        network: Tr.tr("The original network profile is active again on the same interface."),
        bluetooth: Tr.tr("Trusted devices disconnected during sleep were reconnected."),
        dns: Tr.tr("The local DNS cache was cleared. Try the original address again."),
        autostart: Tr.tr("Repaired an invalid path in an autostart entry. The application was not launched."),
        gtk: Tr.tr("Restored missing or damaged GTK styles from the current palette."),
        qt: Tr.tr("Restored missing or damaged Qt colors from the current palette."),
        icons: Tr.tr("Rebuilt an unreadable or missing icon index."),
        mime: Tr.tr("Rebuilt the application index to match installed shortcuts."),
        fonts: Tr.tr("Rebuilt missing or damaged personal font caches."),
        bindings: Tr.tr("Restored missing shell shortcuts on free keys."),
        environment: Tr.tr("Updated stale session variables for new applications."),
        cursor: Tr.tr("Reapplied the saved cursor theme and size after a mismatch."),
    })
    readonly property var states: ({
        explicit: Tr.tr("The selected cache settings were explicitly overridden. Trial skipped."),
        stable: Tr.tr("The desktop responded at 45 seconds and again after five minutes."),
        crashed: Tr.tr("The shell crashed during the trial. Review the crash history."),
        trial: Tr.tr("Waiting for the desktop readiness check"),
        ready: Tr.tr("The desktop responded during the trial. The cause of the crash is still unknown."),
        unhealthy: Tr.tr("The desktop did not confirm readiness during the trial."),
        incomplete: Tr.tr("The desktop responded once. The session ended before the five-minute check."),
        interrupted: Tr.tr("The trial ended before readiness could be confirmed."),
        partial: Tr.tr("Only some devices reconnected. Check Bluetooth settings."),
        empty: Tr.tr("The DNS cache is already empty."),
        noResolver: Tr.tr("systemd-resolved is unavailable. Check which DNS service your connection uses."),
        blocked: Tr.tr("Check the service settings and journal before restarting."),
        resume: Tr.tr("Start limit reached. Check the first failure before resetting the limit."),
        unavailable: Tr.tr("Cannot reach the user service manager."),
        cooldown: Tr.tr("Failed again. Automatic retry is paused for 24 hours."),
        changed: Tr.tr("The service state changed. Check again."),
        ok: Tr.tr("No applicable fixes"),
        found: Tr.tr("Repair available"),
        fixed: Tr.tr("Repair verified"),
        reverted: Tr.tr("Verification failed. Previous files restored."),
        failed: Tr.tr("Check or repair failed"),
        conflict: Tr.tr("Undo blocked. Check for later changes."),
        undone: Tr.tr("Repair undone"),
        checking: Tr.tr("Verification interrupted")
    })
    FeatureBackend { id: worker; helper: "self_healing.py" }
    function request(args: var, payload = null): void {
        worker.call(args, payload, result => {
            if (!result?.rules) return;
            if (["wake", "auto"].includes(args[0]) && root.refreshPending && !root.locked) {
                root.refreshPending = false;
                if (result.active && result.rules.widgets) root.refreshWidgets();
            }
            root.crashes = result.crashes ?? [];
            root.trialScope = result.trialScope ?? "both";
            root.trialPending = !!result.trialPending;
            root.rules = result.rules;
            root.history = result.history;
            root.status = result.status;
            for (const event of result.events) {
                if (root.locked) break;
                const success = ["fixed", "undone", "ready", "stable"].includes(event.state);
                Toaster.toast(root.label(event.rule), root.explain(event),
                    "build", success ? Toast.Success : Toast.Warning, 15000,
                    {name:"hics", key:"recovery", detail:event.rule, stamp:Date.now()*1000,
                     healingId:event.id, repairId:event.undoable ? event.id : ""});
            }
        });
    }
    Timer {
        id: trialCheck
        interval: 50000
        running: !!Quickshell.env("HICS_CACHE_TRIAL") && !Quickshell.env("HYPRSTACK_NESTED")
        onTriggered: if (!root.locked) root.request(["trial-status"])
    }
    Timer {
        id: followup
        interval: 310000
        running: !!Quickshell.env("HICS_CACHE_TRIAL") && !Quickshell.env("HYPRSTACK_NESTED")
        onTriggered: if (!root.locked) root.request(["trial-status"])
    }
    function undo(token: string): void {
        if (!locked) request(["undo", token]);
    }
    function refreshWidgets(): void {
        Audio.refreshNodes();
        Nmcli.refreshOnConnectionChange();
        Hypr.refreshToplevels();
        Hypr.refreshMonitors();
        Hypr.extras.refreshDevices();
    }
    function schedule(action: string): void {
        if (Quickshell.env("HYPRSTACK_NESTED")) return;
        if (action === "wake") refreshPending = true;
        if (pending !== "auto") pending = action;
        if (!locked) delay.restart();
    }
    onLockedChanged: {
        if (!locked && ["ready","trial"].includes(status.startup) && !trialCheck.running) request(["trial-status"]);
        if (!locked && beforeSleep?.resumed) linksDelay.restart();
        if (!locked && dnsPending) failuresDelay.restart();
        if (locked) delay.stop();
        else if (pending) delay.restart();
        else if (refreshPending) schedule("wake");
    }
    Connections {
        target: LaunchIssues
        function onFreshFailures(failures: var): void {
            if (Quickshell.env("HYPRSTACK_NESTED") || !LaunchIssues.automatic) return;
            if (root.rules.dns && failures.some(row => row.key === "dns")) {
                root.dnsPending = Math.max(...failures.filter(row => row.key === "dns").map(row => row.stamp/1000));
                failuresDelay.restart();
            }
            if (failures.some(row => row.name.endsWith("@autostart.service") ? root.rules.autostart : root.rules[row.name] === true))
                failuresDelay.restart();
        }
    }
    Timer {
        id: failuresDelay
        interval: 1800
        onTriggered: {
            if (root.locked) { root.schedule("auto"); return; }
            if (root.busy) { restart(); return; }
            if (root.dnsPending) {
                const age = Date.now() - root.dnsPending;
                root.dnsPending = 0;
                if (age >= 0 && age < 120000) root.request(["lookup"]);
            }
            root.request(["failures"]);
        }
    }
    function activeProfile(): var {
        if (!rules.network || Nmcli.state.tunnelActive !== false) return null;
        const connected = Nmcli.deviceStatus.filter(d => d.connected);
        const device = connected.length === 1 ? connected[0] : null;
        return device?.connectionUuid ? {uuid:device.connectionUuid, iface:device.interface} : null;
    }
    onRulesChanged: lastProfile = activeProfile()
    Connections {
        target: NetworkService
        enabled: root.rules.network === true && LaunchIssues.automatic && !Quickshell.env("HYPRSTACK_NESTED")
        function onStateChanged(): void {
            if (root.sleeping) return;
            const previous = root.lastProfile;
            root.lastProfile = root.activeProfile();
            if (root.beforeSleep?.network && (Nmcli.isConnected || Nmcli.state.tunnelActive))
                root.beforeSleep.network = null;
            if (!previous || root.lastProfile || root.beforeSleep || Nmcli.state.tunnelActive) return;
            const lost = Nmcli.deviceStatus.find(d => d.interface === previous.iface && d.linkLost && !d.connected);
            if (lost) {
                root.beforeSleep = {network:previous, bluetooth:[], resumed:Date.now()};
                linksDelay.restart();
            }
        }
    }
    // Once BlueZ reconnects a device after wake, never reconnect it again
    // from this snapshot, even if the user disconnects it during the grace period.
    Instantiator {
        active: !!root.beforeSleep?.resumed && root.beforeSleep.bluetooth.length > 0
        model: Bluetooth.devices.values
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged(): void {
                const snapshot = root.beforeSleep;
                if (!snapshot?.resumed || !modelData?.connected) return;
                snapshot.bluetooth = snapshot.bluetooth.filter(address => address !== modelData.address);
            }
        }
    }
    Connections {
        target: SessionManager
        function onAboutToSleep(): void {
            root.sleeping = true;
            linksDelay.stop();
            root.beforeSleep = null;
            if (Quickshell.env("HYPRSTACK_NESTED") || !LaunchIssues.automatic) return;
            const profile = root.activeProfile();
            const addresses = root.rules.bluetooth ? Bluetooth.devices.values
                .filter(d => d.paired && d.connected && d.trusted).map(d => d.address).slice(0,4) : [];
            if (profile || addresses.length) root.beforeSleep = {network:profile, bluetooth:addresses};
        }
        function onResumed(): void {
            root.sleeping = false;
            root.lastProfile = root.activeProfile();
            root.schedule("wake");
            if (root.beforeSleep) {
                root.beforeSleep = Object.assign({}, root.beforeSleep, {resumed:Date.now()});
                linksDelay.restart();
            }
        }
    }
    Timer {
        id: linksDelay
        interval: 6000
        onTriggered: {
            if (!root.beforeSleep) return;
            if (Date.now() - root.beforeSleep.resumed > 90000) { root.beforeSleep = null; return; }
            if (root.locked || root.busy) { restart(); return; }
            const context = root.beforeSleep;
            root.beforeSleep = null;
            if (LaunchIssues.automatic && (context.network || context.bluetooth.length)) root.request(["links"], context);
        }
    }
    Timer {
        id: delay
        interval: 1800
        onTriggered: {
            if (root.locked || !root.pending) return;
            const action = root.pending;
            root.pending = "";
            root.request([action]);
        }
    }
}
