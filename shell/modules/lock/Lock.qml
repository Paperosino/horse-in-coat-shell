pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.components.misc

Scope {
    id: root
    property alias lock: lockObject
    property bool transitioning: false
    function requestLock(): void {
        if (!transitioning) lockObject.locked = true;
    }

    WlSessionLock {
        id: lockObject

        signal unlock

        LockSurface {
            lock: lockObject
            pam: pamObject
        }
    }

    Pam {
        id: pamObject

        lock: lockObject
    }

    Loader {
        asynchronous: true
        active: true
        onLoaded: active = false

        // Force a load of a screencopy so the one in the lock works
        // My guess is the ICC backend loads async on first request, which if the lock is
        // the first request it fails to capture (because it's async and the compositor
        // refuses capture when locked)
        sourceComponent: ScreencopyView {
            captureSource: Quickshell.screens[0]
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "lock"
        description: "Lock the current session"
        onPressed: root.requestLock()
    }

    IpcHandler {
        function lock(): void {
            root.requestLock();
        }

        function isLocked(): bool {
            return lockObject.locked;
        }

        target: "lock"
    }
}
