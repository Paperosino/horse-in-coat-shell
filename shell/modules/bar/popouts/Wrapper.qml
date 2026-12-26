pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Hyprstack.Config
import qs.components
import qs.services
import qs.modules.nexus
import qs.modules.windowinfo

Item {
    id: root

    required property ShellScreen screen
    required property real offsetScale

    readonly property alias content: contentObject
    readonly property alias winfo: winfo
    readonly property alias nexus: nexus

    readonly property real nonAnimWidth: children.find(c => c.shouldBeActive)?.implicitWidth ?? contentObject.implicitWidth
    readonly property real nonAnimHeight: children.find(c => c.shouldBeActive)?.implicitHeight ?? contentObject.implicitHeight
    readonly property Item current: (contentObject.item as Content)?.current ?? null
    readonly property bool isDetached: detachedMode.length > 0

    property alias currentName: popoutState.currentName
    property alias hasCurrent: popoutState.hasCurrent
    property alias trayTarget: popoutState.trayTarget
    property alias taskButton: popoutState.taskButton
    property real currentCenter

    property HyprlandToplevel inspectedClient
    readonly property bool privateScreen: Presentation.privateOn(screen)
    readonly property bool invalidInspector: detachedMode === "winfo"
        && (privateScreen || !inspectedClient?.lastIpcObject.mapped)
    function dismissInvalidInspector(): void {
        if (invalidInspector) close();
    }
    onInvalidInspectorChanged: if (invalidInspector) Qt.callLater(dismissInvalidInspector)
    // Drop late requests as well as an already open preview. Otherwise an
    // invisible popup remains current and reappears when the presentation ends.
    readonly property bool blockedPreview: privateScreen && hasCurrent && !isDetached
        && (currentName === "activewindow" || currentName === "tasks")
    function dismissBlockedPreview(): void {
        if (blockedPreview) hasCurrent = false;
    }
    onBlockedPreviewChanged: if (blockedPreview) Qt.callLater(dismissBlockedPreview)
    property string detachedMode
    property string queuedMode

    // Dummy object so Tokens attached prop resolves to global config
    // Anim configs are not per-monitor
    readonly property QtObject dummy: QtObject {}
    property int animLength: dummy.Tokens.anim.durations.expressiveDefaultSpatial
    property var animCurve: dummy.Tokens.anim.expressiveDefaultSpatial // The easingCurve type is Qt 6.11+ so we gotta use var for now

    function setAnims(detach: bool): void {
        const type = `expressive${detach ? "Slow" : "Default"}Spatial`;
        animLength = dummy.Tokens.anim.durations[type];
        animCurve = dummy.Tokens.anim[type];
    }

    function detach(mode: string): void {
        const client = mode === "winfo" ? Hypr.activeToplevelFor(screen) : null;
        if (mode === "winfo" && (privateScreen || !client?.lastIpcObject.mapped)) return;
        setAnims(true);
        if (mode === "winfo") {
            inspectedClient = client;
            detachedMode = mode;
        } else {
            queuedMode = mode;
            detachedMode = "any";
        }
        setAnims(false);
        focus = true;
    }

    function close(): void {
        hasCurrent = false;
        detachedMode = "";
        inspectedClient = null;
    }

    implicitWidth: nonAnimWidth
    implicitHeight: nonAnimHeight

    focus: hasCurrent
    Keys.onEscapePressed: {
        // Forward escape to password popout if active, otherwise close
        if (currentName === "wirelesspassword" && contentObject.item) {
            const passwordPopout = (contentObject.item as Content)?.current as WirelessPassword;
            if (passwordPopout) {
                passwordPopout.closeDialog();
                return;
            }
        }
        close();
    }

    Keys.onPressed: event => {
        // Don't intercept keys when password popout is active - let it handle them
        if (currentName === "wirelesspassword") {
            event.accepted = false;
        }
    }

    PopoutState {
        id: popoutState

        screen: root.screen

        onDetachRequested: mode => root.detach(mode)
    }

    HyprlandFocusGrab {
        active: root.isDetached
        windows: [QsWindow.window]
        onCleared: root.close()
    }

    Binding {
        when: root.isDetached || (root.hasCurrent && (root.currentName === "wirelesspassword" || root.currentName === "network"))

        target: QsWindow.window
        property: "WlrLayershell.keyboardFocus"
        value: WlrKeyboardFocus.OnDemand
    }

    Comp {
        id: contentObject

        shouldBeActive: !root.detachedMode && (root.hasCurrent || (root.currentName === "tasks" && root.offsetScale < 1))
        spatialOnly: root.currentName === "tasks"
        anchors.fill: parent

        sourceComponent: Content {
            popouts: popoutState
        }
    }

    Comp {
        id: winfo

        visible: !root.privateScreen
        shouldBeActive: root.detachedMode === "winfo" && !root.privateScreen
        anchors.centerIn: parent

        sourceComponent: WindowInfo {
            screen: root.screen
            client: root.inspectedClient
        }
    }

    Comp {
        id: nexus

        shouldBeActive: root.detachedMode === "any"
        anchors.centerIn: parent

        sourceComponent: StyledClippingRect {
            radius: Tokens.rounding.extraLarge
            implicitWidth: nexusInner.implicitWidth
            implicitHeight: nexusInner.implicitHeight

            Nexus {
                id: nexusInner

                anchors.fill: parent
                nState.screen: root.screen
                nState.animatingContainer: nexus.opacity < 1
                nState.currentPageIdx: ["appearance", "network", "bluetooth", "audio"].indexOf(root.queuedMode)
                onClose: root.close()
            }
        }
    }

    Behavior on implicitWidth {
        Anim {
            duration: root.animLength
            easing: root.animCurve
        }
    }

    Behavior on implicitHeight {
        enabled: root.offsetScale < 1

        Anim {
            duration: root.animLength
            easing: root.animCurve
        }
    }

    component Comp: Loader {
        id: comp

        property bool shouldBeActive
        property bool spatialOnly

        active: false
        opacity: 0

        // Makes the loader load on the same frame shouldBeActive becomes true, which ensures size is set
        states: State {
            name: "active"
            when: comp.shouldBeActive

            PropertyChanges {
                comp.opacity: 1
                comp.active: true
            }
        }

        transitions: [
            Transition {
                from: ""
                to: "active"

                SequentialAnimation {
                    PropertyAction {
                        property: "active"
                    }
                    Anim {
                        type: Anim.DefaultEffects
                        property: "opacity"
                        duration: comp.spatialOnly ? 0 : comp.Tokens.anim.durations.expressiveDefaultEffects
                    }
                }
            },
            Transition {
                from: "active"
                to: ""

                SequentialAnimation {
                    Anim {
                        type: Anim.DefaultEffects
                        property: "opacity"
                        duration: comp.spatialOnly ? 0 : comp.Tokens.anim.durations.expressiveDefaultEffects
                    }
                    PropertyAction {
                        property: "active"
                    }
                }
            }
        ]
    }
}
