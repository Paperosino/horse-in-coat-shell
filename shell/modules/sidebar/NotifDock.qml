pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services

Item {
    id: root

    required property Props props
    required property ScreenState screenState
    readonly property int notifCount: Notifs.notClosed.length

    readonly property string query: search.text.trim().toLocaleLowerCase()
    readonly property var matches: !query ? Notifs.notClosed : Notifs.notClosed.filter(n =>
        n.appName.toLocaleLowerCase().includes(query) || n.summary.toLocaleLowerCase().includes(query)
        || n.searchBody.includes(query))
    onQueryChanged: view.contentY = 0
    Connections {
        target: root.screenState
        function onSidebarChanged() {
            if (!root.screenState.sidebar) search.clear();
        }
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: root.screenState.sidebar && search.visible
        onActivated: { search.forceActiveFocus(); search.selectAll(); }
    }

    ColumnLayout {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: Tr.tr("Notifications")
                font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
            StyledRect {
                implicitWidth: Math.max(height, badge.implicitWidth + 2 * Tokens.padding.small)
                implicitHeight: badge.implicitHeight + Tokens.padding.small
                radius: height / 2
                color: Colours.palette.m3primaryContainer
                StyledText {
                    id: badge
                    anchors.centerIn: parent
                    text: root.query ? root.matches.length + " / " + root.notifCount : root.notifCount
                    color: Colours.palette.m3onPrimaryContainer
                    font: Tokens.font.label.large
                }
            }
            IconButton {
                objectName: "closeNotificationCenter"
                icon: "close"
                type: IconButton.Tonal
                hintText: Accessible.name
                onClicked: root.screenState.sidebar = false
                Accessible.name: Tr.tr("Close notification center")
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: width >= 362 * Tokens.scale ? 2 : 1
            rowSpacing: Tokens.spacing.small
            columnSpacing: Tokens.spacing.small

            IconTextButton {
                objectName: "notificationDoNotDisturb"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                icon: Notifs.dnd ? "do_not_disturb_on" : "notifications_active"
                text: Tr.tr("Do not disturb")
                type: IconTextButton.Tonal
                isToggle: true
                checked: Notifs.dnd
                onClicked: Notifs.dnd = !Notifs.dnd
            }
            IconTextButton {
                visible: root.notifCount > 0 && !root.query
                icon: "clear_all"
                objectName: "clearAllNotifications"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: Tr.tr("Clear all")
                type: IconTextButton.Tonal
                inactiveColour: Colours.palette.m3surfaceContainerHigh
                inactiveOnColour: Colours.palette.m3onSurface
                onClicked: Notifs.clearAll()
            }
        }

        SearchBar {
            id: search
            objectName: "notificationSearch"
            Layout.fillWidth: true
            visible: root.notifCount > 0 || text.length > 0
            placeholderText: Tr.tr("Search notifications")
            bg.color: Colours.palette.m3surfaceContainerHigh
            Keys.onEscapePressed: if (text.length) clear(); else root.screenState.sidebar = false
        }
        StyledText {
            Layout.fillWidth: true
            visible: Notifs.lastError !== ""
            text: Notifs.lastError
            textFormat: Text.PlainText
            color: Colours.palette.m3error
            font: Tokens.font.body.small
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }
    }

    ClippingRectangle {
        id: clipRect

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: Tokens.spacing.medium
        radius: Tokens.rounding.medium
        color: "transparent"

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.max(0, parent.width - Tokens.padding.medium * 2)
            visible: root.matches.length === 0
            spacing: Tokens.spacing.medium

            StyledRect {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 112 * Tokens.scale
                implicitHeight: 84 * Tokens.scale
                radius: height / 2
                color: Notifs.dnd ? Colours.palette.m3tertiaryContainer : Colours.palette.m3primaryContainer
                MaterialIcon {
                    anchors.centerIn: parent
                    text: root.query ? "search" : Notifs.dnd ? "notifications_off" : "notifications_none"
                    color: Notifs.dnd ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onPrimaryContainer
                    fontStyle: Tokens.font.icon.builders.extraLarge.scale(1.4).build()
                }
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                text: root.query ? Tr.tr("No results") : Tr.tr("No notifications")
                color: Colours.palette.m3onSurface
                font: Tokens.font.title.medium
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                visible: !root.query
                text: Tr.tr("New notifications and screenshots appear here.")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        StyledFlickable {
            id: view

            objectName: "notificationCenterScroll"
            anchors.fill: parent
            flickableDirection: Flickable.VerticalFlick
            contentWidth: width
            contentHeight: notifList.implicitHeight

            StyledScrollBar.vertical: StyledScrollBar { flickable: view }

            NotifDockList {
                id: notifList
                filtered: root.query.length > 0
                matches: root.matches
                props: root.props
                screenState: root.screenState
                container: view
            }
        }
    }
}
