import QtQuick
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.components
import qs.services

Item {
    id: root

    required property ScreenState screenState

    implicitWidth: icon.implicitHeight + Tokens.padding.small
    implicitHeight: icon.implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: Tr.tr("Notification center")
    Accessible.description: Tr.tr("Unread notifications: %1").arg(Notifs.unreadCount)

    transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
    StateLayer {
        id: pressArea1
        anchors.fill: undefined
        anchors.centerIn: parent
        implicitWidth: implicitHeight
        implicitHeight: icon.implicitHeight + Tokens.padding.small
        radius: Tokens.rounding.full
        keyboardFocusable: true
        hintText: root.Accessible.name + " · " + root.Accessible.description
        onClicked: ShellState.setNotificationCenter(root.screenState, !root.screenState.sidebar)
    }

    MaterialIcon {
        id: icon

        anchors.centerIn: parent
        text: Notifs.dnd || NotificationPolicy.paused ? "notifications_paused" : "notifications"
        color: root.screenState.sidebar || Notifs.unreadCount > 0 ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
        fontStyle: Tokens.font.icon.builders.small.weight(Font.Bold).build()
        fill: root.screenState.sidebar || Notifs.unreadCount > 0 ? 1 : 0
    }

    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: -4 * Tokens.scale
        anchors.topMargin: -5 * Tokens.scale
        visible: Notifs.unreadCount > 0
        width: Math.max(height, badge.implicitWidth + 5 * Tokens.scale)
        height: 13 * Tokens.scale
        radius: 7 * Tokens.scale
        color: Colours.palette.m3primary

        StyledText {
            id: badge
            anchors.centerIn: parent
            text: Notifs.unreadCount > 99 ? "99+" : Notifs.unreadCount
            color: Colours.palette.m3onPrimary
            font: Tokens.font.label.builders.small.size(6.75 * Tokens.scale).weight(Font.Bold).build()
        }
    }
}
