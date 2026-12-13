import QtQuick
import Quickshell
import Quickshell.Io
import "Schedule.js" as Schedule

Item {
    id: root
    required property var pluginApi
    readonly property int target: Schedule.temperature(pluginApi.settings, clock.hours)
    property int applied: 0
    property bool stopping: false
    property bool failed: false

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Reconfigure only our child. Wait for it to release the compositor protocol.
    function reconcile(): void {
        if (stopping) return;
        if (sunset.running) {
            if (applied === target) return;
            stopping = true;
            sunset.running = false;
        } else if (target) {
            applied = target;
            sunset.command = ["hyprsunset", "--temperature", String(target)];
            sunset.running = true;
        }
    }
    Timer { id: update; interval: 180; onTriggered: root.reconcile() }
    Component.onCompleted: update.restart()
    onTargetChanged: { failed = false; update.restart(); }
    Process {
        id: sunset
        onExited: {
            root.applied = 0;
            if (root.stopping) {
                root.stopping = false;
                update.restart();
            } else if (root.target) root.failed = true;
        }
    }
}
