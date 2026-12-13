pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import Hyprstack.Config
import qs.components
import qs.services
import qs.utils

// A static, bounded thumbnail. Never start a second live wallpaper renderer.
Item {
    id: root
    implicitWidth: 216 * Tokens.scale
    implicitHeight: width * 0.66
    StyledRect {
        width: root.width * 0.14
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: foot.top
        height: root.height * 0.18
        color: Colours.palette.m3outline
    }
    StyledRect {
        id: foot
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width * 0.38
        height: 5 * Tokens.scale
        radius: height / 2
        color: Colours.palette.m3onSurface
    }
    StyledRect {
        width: root.width
        height: root.width * 0.56
        radius: width * 0.065
        color: Colours.palette.m3onSurface
        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: 4 * Tokens.scale
            radius: parent.width * 0.048
            color: Colours.palette.m3primaryContainer
            Rectangle {
                width: parent.width * 0.9
                height: width
                radius: width / 2
                x: parent.width * 0.4
                y: -height * 0.55
                color: Colours.palette.m3tertiary
            }
            Rectangle {
                width: parent.width * 1.1
                height: width
                radius: width / 2
                y: parent.height * 0.4
                x: -width * 0.28
                color: Colours.palette.m3primary
            }
            Image {
                anchors.fill: parent
                sourceSize.width: 480
                sourceSize.height: 270
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                source: root.visible && Wallpapers.actualCurrent ? Paths.fileUrl(Wallpapers.actualCurrent) : ""
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5 * Tokens.scale
                width: dots.implicitWidth + 10 * Tokens.scale
                height: dots.implicitHeight + 6 * Tokens.scale
                color: Qt.alpha(Colours.palette.m3surface, 0.88)
                radius: height / 2
                Row {
                    id: dots
                    anchors.centerIn: parent
                    spacing: 3 * Tokens.scale
                    Repeater {
                        model: [Colours.palette.m3primary, Colours.palette.m3tertiary, Colours.palette.m3secondary, Colours.palette.m3primary, Colours.palette.m3tertiary]
                        Rectangle { required property color modelData; width: 6 * Tokens.scale; height: width; radius: width / 3; color: modelData }
                    }
                }
            }
        }
    }
}
