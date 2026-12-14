pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.components

Item {
    id: root
    required property bool expanded
    required property Component content
    property real progress: expanded ? 1 : 0

    Layout.fillWidth: true
    implicitHeight: loader.implicitHeight * progress
    visible: progress > 0
    enabled: expanded
    clip: progress < 1
    opacity: progress
    Behavior on progress { Anim { type: Anim.DefaultEffects } }

    // Keep the full-size content alive through a reversal, without relayout.
    Loader {
        id: loader
        width: root.width
        active: root.expanded || root.progress > 0
        sourceComponent: root.content
    }
}
