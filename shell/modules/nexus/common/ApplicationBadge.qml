pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import Hyprstack.Config
import qs.components
import qs.services
import qs.utils

Item {
    id: badge
    required property string label
    required property string icon
    implicitWidth: Math.round(Tokens.font.icon.large.pointSize * 1.8)
    implicitHeight: implicitWidth
    StyledRect {
        anchors.fill: parent
        visible: image.backer.status !== Image.Ready
        color: Colours.palette.m3primaryContainer
        radius: width * 0.34
        StyledText {
            anchors.centerIn: parent
            text: (Array.from(badge.label.trim())[0] || "?").toLocaleUpperCase()
            textFormat: Text.PlainText
            color: Colours.palette.m3onPrimaryContainer
            font: Tokens.font.title.medium
        }
    }
    IconImage {
        id: image
        anchors.centerIn: parent
        implicitSize: badge.width
        asynchronous: true
        source: badge.icon ? Icons.themeIcon(badge.icon, "") : ""
    }
}
