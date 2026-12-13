pragma ComponentBehavior: Bound

import QtQuick
import Hyprstack.Config
import Quickshell
import qs.components
import qs.modules.bar.popouts // Need to import this module so the Wrapper type is the same as others

Item {
    id: root

    required property ShellScreen screen
    required property real borderThickness
    required property bool atBottom

    readonly property alias content: content
    readonly property bool hovered: hover.hovered
    readonly property bool heldOpen: content.isDetached || content.hasCurrent
    property real offsetScale: heldOpen ? 0 : 1
    property real heldWidth: 0
    property real heldHeight: 0
    property real heldX: 0
    property bool detached: false
    function measure() {
        if (!heldOpen) return;
        detached=content.isDetached;
        heldWidth=content.nonAnimWidth;
        heldHeight=content.nonAnimHeight;
        heldX=detached ? (parent.width-heldWidth)/2 :
            Math.max(0, Math.min(content.currentCenter-borderThickness-heldWidth/2,parent.width-heldWidth));
    }
    onHeldOpenChanged: measure()
    onBorderThicknessChanged: measure()
    Component.onCompleted: measure()
    Connections {
        target: root.parent
        function onWidthChanged() { root.measure(); }
    }
    Connections {
        target: content
        function onNonAnimWidthChanged() { root.measure(); }
        function onNonAnimHeightChanged() { root.measure(); }
        function onCurrentCenterChanged() { root.measure(); }
        function onIsDetachedChanged() { root.measure(); }
    }

    visible: width > 0 && height > 0
    clip: true

    HoverHandler { id: hover }

    implicitWidth: heldOpen ? content.implicitWidth : heldWidth
    implicitHeight: Math.max(0, (heldOpen ? content.implicitHeight : heldHeight) * (1 - offsetScale))
    x: heldX
    y: detached ? (parent.height - height) / 2 : atBottom ? parent.height - height : 0

    Behavior on offsetScale {
        Anim { type: Anim.DefaultSpatial }
    }

    Behavior on x {
        enabled: root.offsetScale === 0 && !content.isDetached
        Anim {
            duration: GlobalConfig.appearance.reducedMotion ? 0 : content.animLength
            easing: content.animCurve
        }
    }

    Wrapper {
        id: content

        screen: root.screen
        offsetScale: root.offsetScale

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.atBottom ? root.height - height + (height + 5) * root.offsetScale
            : (-height - 5) * root.offsetScale
    }
}
