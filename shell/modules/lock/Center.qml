import "center"
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services
import qs.utils

ColumnLayout {
    id: root

    required property var lock
    required property real availableWidth
    required property real availableHeight
    readonly property bool shortPanel: availableHeight < 490 * Tokens.scale
    readonly property int centerWidth: Math.max(1, Math.min(availableWidth,
        Math.max(350 * Tokens.scale, Tokens.sizes.lock.centerWidth * Math.min(1, availableHeight / 1000))))
    readonly property real centerScale: Math.min(0.85, centerWidth / (750 * Tokens.scale), availableHeight / (1100 * Tokens.scale))
    Layout.preferredWidth: centerWidth
    Layout.minimumWidth: centerWidth
    Layout.fillWidth: false
    Layout.fillHeight: true
    spacing: shortPanel ? Tokens.spacing.extraSmall : Tokens.spacing.medium
    Item { Layout.fillHeight: true }

    Clock {
        Layout.alignment: Qt.AlignHCenter
        visible: root.availableHeight > 300 * Tokens.scale
        centerScale: root.centerScale
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter

        visible: root.availableHeight > 350 * Tokens.scale
        text: Time.format("dddd, d MMMM")
        color: Colours.palette.m3primary
        font: Tokens.font.title.builders.medium.weight(Font.DemiBold).build()
    }

    ProfilePic {
        Layout.alignment: Qt.AlignHCenter
        visible: root.availableHeight > 416 * Tokens.scale
        centerWidth: Math.min(root.centerWidth, root.availableHeight * 0.37)
    }
    StyledText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: SysInfo.user
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
    }

    PasswordInput {
        Layout.alignment: Qt.AlignHCenter
        centerScale: 1
        centerWidth: root.centerWidth
        lock: root.lock
    }

    StateMessage {
        Layout.fillWidth: true
        pam: root.lock.pam
    }
    Item { Layout.fillHeight: true }
}
