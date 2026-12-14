pragma ComponentBehavior: Bound

import QtQuick
import Hyprstack.Config
import qs.components

Item {
    id: root
    readonly property var container: parent

    required property ScreenState screenState
    required property bool sidebarVisible
    readonly property real nonAnimWidth: content.implicitWidth

    readonly property bool shouldBeActive: screenState.session && Config.session.enabled
    property real offsetScale: shouldBeActive ? 0 : 1
    property real sidebarOffset: sidebarVisible ? 14 : 0

    visible: offsetScale < 1
    anchors.rightMargin: (-implicitWidth - 5 - sidebarOffset) * offsetScale
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight || 510 // Hard coded fallback for first open
    opacity: 1 - offsetScale

    Behavior on offsetScale {
        Anim {}
    }

    function dismiss() {
        const panel = content.item as ControlCenter;
        if (panel) panel.dismiss();
        else screenState.session = false;
    }

    Connections {
        target:root.screenState
        function onSessionChanged() {
            if (!root.screenState.session && !root.visible) root.screenState.controlCenter=false;
        }
    }
    onVisibleChanged: if (!visible && !screenState.session) screenState.controlCenter=false
    Component {
        id: center
        ControlCenter {
            screenState:root.screenState
            running:root.shouldBeActive
            edgeGap:root.container.edgeGap
            attachLeft:root.container.position === "top-left"
            maxWidth:Math.max(1,root.container.availableWidth-2*(root.container?.gap ?? 0))
            maxHeight:Math.max(1,root.container.availableHeight-2*(root.container?.gap ?? 0))
        }
    }
    Component {
        id: legacy
        Content {
            screenState: root.screenState
            maxWidth: root.container.availableWidth
            maxHeight: root.container.availableHeight
        }
    }
    Loader {
        id: content

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left

        active: root.shouldBeActive || root.visible

        sourceComponent: root.screenState.controlCenter ? center : legacy
    }
}
