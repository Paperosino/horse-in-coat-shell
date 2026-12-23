pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Hyprstack
import Hyprstack.I18n
import Hyprstack.Services
import qs.components

Singleton {
    id: root
    property var rules: ({})
    property var status: ({})
    property var history: []
    property string pending: ""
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
        return (states[event.state] ?? event.state) + (event.reason ? " · " + event.reason : "");
    }
    readonly property var labels: ({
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
    function request(args: var): void {
        worker.call(args, null, result => {
            if (!result?.rules) return;
            if (["wake", "auto"].includes(args[0]) && root.refreshPending && !root.locked) {
                root.refreshPending = false;
                if (result.active && result.rules.widgets) root.refreshWidgets();
            }
            root.rules = result.rules;
            root.history = result.history;
            root.status = result.status;
            for (const event of result.events) {
                if (root.locked) break;
                const success = ["fixed", "undone"].includes(event.state);
                Toaster.toast(root.label(event.rule), root.explain(event),
                    "build", success ? Toast.Success : Toast.Warning, 15000,
                    {name:"hics", key:"recovery", detail:event.rule, stamp:Date.now()*1000,
                     healingId:event.id, repairId:event.undoable ? event.id : ""});
            }
        });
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
        if (locked) delay.stop();
        else if (pending) delay.restart();
        else if (refreshPending) schedule("wake");
    }
    Connections {
        target: LaunchIssues
        function onFreshFailures(failures: var): void {
            if (Quickshell.env("HYPRSTACK_NESTED") || !LaunchIssues.automatic) return;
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
            root.request(["failures"]);
        }
    }
    Connections {
        target: SessionManager
        function onResumed(): void { root.schedule("wake"); }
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
