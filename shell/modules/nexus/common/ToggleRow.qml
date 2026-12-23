import Hyprstack.Config
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.components.controls
import qs.services

StyledSwitch {
    id: root

    property string subtext
    property alias first: bg.first
    property alias last: bg.last
    property alias grouped: bg.grouped
    property alias autoFirst: bg.autoFirst
    property alias autoLast: bg.autoLast
    readonly property bool settingsRow: true
    readonly property alias bg: bg

    Layout.fillWidth: true
    horizontalPadding: Tokens.padding.largeIncreased
    verticalPadding: Tokens.padding.large
    font: Tokens.font.body.medium
    implicitWidth: implicitContentWidth + implicitIndicatorWidth + horizontalPadding * 2
    implicitHeight: Math.max(60 * Tokens.scale, Math.max(implicitContentHeight, implicitIndicatorHeight) + verticalPadding * 2)
    cLayer: 2
    indicator.anchors.verticalCenter: verticalCenter
    indicator.anchors.right: right
    indicator.anchors.rightMargin: root.horizontalPadding
    onPressed: stateLayer.press(stateLayer.mouseX, stateLayer.mouseY)

    Accessible.description: subtext
    SettingsHint { showing: root.hovered && !root.pressed; message: root.subtext }

    background: ConnectedRect {
        id: bg

        pressAmount: feedback.amount
        transform: ButtonPress { id: feedback; input: stateLayer; down: stateLayer.motionPressed }
        StateLayer {
            id: stateLayer

            disabled: root.disabled
            manualPressOverride: root.pressed
        }
    }

    contentItem: Item {
        anchors.left: parent.left
        anchors.right: root.indicator.left
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: Tokens.spacing.medium
        implicitWidth: column.implicitWidth
        implicitHeight: column.implicitHeight

        Column {
            id: column

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacing.extraSmall

            StyledText {
                id: label

                anchors.left: parent.left
                anchors.right: parent.right
                text: root.text
                font: root.font
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right
                visible: root.subtext
                text: root.subtext
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }
    }
}
