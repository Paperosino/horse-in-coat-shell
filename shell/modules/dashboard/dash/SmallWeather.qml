import QtQuick
import Hyprstack.Config
import qs.components
import qs.services

Item {
    id: root

    property bool inHeader: false
    readonly property color ink: inHeader ? Colours.palette.m3onSurface : Colours.palette.m3onSecondaryContainer
    anchors.centerIn: inHeader ? undefined : parent

    implicitWidth: icon.implicitWidth + info.implicitWidth + info.anchors.leftMargin
    implicitHeight: Math.max(icon.implicitHeight, info.implicitHeight) + (inHeader ? 0 : Tokens.padding.largeIncreased * 2)

    Component.onCompleted: if (!inHeader) Weather.reload()

    MaterialIcon {
        id: icon

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left

        animate: true
        text: Weather.icon
        color: root.ink
        fontStyle: Tokens.font.icon.builders.extraLarge.scale(1.6).build()
    }

    Column {
        id: info

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: icon.right
        anchors.leftMargin: Tokens.spacing.largeIncreased

        spacing: Tokens.spacing.extraSmall

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter

            animate: true
            visible: !!Weather.cc
            text: Weather.temp
            color: root.ink
            font: Tokens.font.headline.builders.medium.width(110).weight(Font.DemiBold).build()
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter

            animate: true
            color: root.ink
            text: Weather.description
            font: Tokens.font.body.small

            elide: Text.ElideRight
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            horizontalAlignment: Text.AlignHCenter
            width: Math.min(implicitWidth, Math.max(1, (root.inHeader ? 260 * Tokens.scale : root.parent.width) - icon.implicitWidth - info.anchors.leftMargin - Tokens.padding.extraLargeIncreased))
        }
    }
}
