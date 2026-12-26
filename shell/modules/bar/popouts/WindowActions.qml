pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Hyprland
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services

Row {
    id: root

    required property HyprlandToplevel window
    property bool showActivate: false
    readonly property bool minimized: Hypr.isMinimized(window)
    readonly property bool maximized: Hypr.isMaximized(window)
    signal requested(string operation)

    spacing: 4 * Tokens.scale

    Action {
        visible: root.showActivate && !root.minimized
        icon: "open_in_full"
        label: Tr.tr("Open")
        onClicked: root.requested("activate")
    }
    Action {
        icon: root.minimized ? "open_in_full" : "minimize"
        label: root.minimized ? Tr.tr("Restore") : Tr.tr("Minimize")
        onClicked: root.requested(root.minimized ? "restore" : "minimize")
    }
    Action {
        icon: root.maximized ? "filter_none" : "crop_square"
        label: root.maximized ? Tr.tr("Restore window size") : Tr.tr("Maximize")
        onClicked: root.requested("maximize")
    }
    Action {
        icon: "close"
        label: Tr.tr("Close")
        danger: true
        onClicked: root.requested("close")
    }

    component Action: Rectangle {
        required property string icon
        required property string label
        property bool danger
        signal clicked
        width: 38 * Tokens.scale
        height: 30 * Tokens.scale
        radius: Tokens.rounding.small
        color: mouse.containsMouse ? Colours.palette.m3surfaceContainerHighest : "transparent"
        Behavior on color { CAnim {} }
        MaterialIcon {
            anchors.centerIn: parent
            text: parent.icon
            color: parent.danger ? Colours.palette.m3error : Colours.palette.m3onSurface
        }
        transform: ButtonPress { input: mouse }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: parent.label
            Accessible.onPressAction: parent.clicked()
            onClicked: parent.clicked()
            ShellHint { message: mouse.Accessible.name; showing: mouse.containsMouse && !mouse.pressed }
        }
    }
}
