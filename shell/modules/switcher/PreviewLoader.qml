pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Wayland

Loader {
    id: root

    required property bool requested
    readonly property bool readyFrame: (item as ScreencopyView)?.hasContent ?? false
    property bool retried: false
    property bool resetting: false

    active: requested && !resetting
    onRequestedChanged: if (!requested) retried = false

    // A focus handoff can end a capture before the first frame arrives.
    // Retry once per visible interval, never while hidden or private.
    Timer {
        interval: 600
        running: root.requested && !root.readyFrame && !root.retried
        onTriggered: {
            if (!root.requested || root.readyFrame || root.retried) return;
            root.retried = true;
            root.resetting = true;
            Qt.callLater(() => root.resetting = false);
        }
    }
}
