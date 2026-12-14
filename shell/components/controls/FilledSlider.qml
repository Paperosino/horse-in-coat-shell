import QtQuick
import QtQuick.Templates
import Hyprstack.Config
import qs.components
import qs.services

Slider {
    id: root

    ControlFocusRing {
        visible: root.visualFocus && root.enabled
        radius: Tokens.rounding.full
    }

    required property string icon
    property bool showNumber: false
    property color accent: Colours.palette.m3primary
    property color accentInk: Colours.palette.m3onPrimary
    readonly property bool emphasized: pressed || showNumber || visualFocus
    Accessible.description: Math.round(value * 100) + "%"

    orientation: Qt.Vertical

    background: StyledRect {
        color: Colours.palette.m3surfaceContainerHighest
        radius: Tokens.rounding.full

        StyledRect {
            anchors.left: parent.left
            anchors.right: parent.right

            y: root.handle.y
            implicitHeight: parent.height - y

            color: Qt.alpha(root.accent, root.emphasized ? 0.78 : 0.42)
            radius: parent.radius
        }
    }

    handle: Item {
        id: handle


        y: root.visualPosition * (root.availableHeight - height)
        Behavior on y {
            enabled: !root.pressed
            Anim { type: Anim.StandardLarge }
        }
        implicitWidth: root.width
        implicitHeight: root.width

        StyledRect {
            id: rect

            anchors.fill: parent

            color: root.emphasized ? root.accent : Colours.palette.m3inverseSurface
            radius: Tokens.rounding.full

            MouseArea {
                id: handleInteraction

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.NoButton
            }

            MaterialIcon {
                id: icon

                anchors.centerIn: parent
                visible: !number.visible
                text: root.icon
                color: root.emphasized ? root.accentInk : Colours.palette.m3inverseOnSurface
                fontStyle: Tokens.font.icon.medium
            }
            Text {
                id: number
                objectName: "osdNumber"
                anchors.fill: parent
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                visible: root.pressed || root.showNumber
                text: String(Math.round(root.value * 100))
                font: Tokens.font.body.small
                scale: Math.min(1, width / Math.max(1, contentWidth), height / Math.max(1, contentHeight))
                fontSizeMode: Text.Fit
                maximumLineCount: 1
                color: root.emphasized ? root.accentInk : Colours.palette.m3inverseOnSurface
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
