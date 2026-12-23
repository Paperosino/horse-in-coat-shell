pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.images
import qs.services
import qs.utils

StyledRect {
    id: root
    signal clicked
    implicitHeight: 78 * Tokens.scale
    color: accountPress.containsMouse ? Colours.palette.m3surfaceContainerHigh : "transparent"
    radius: accountPress.pressed ? Tokens.rounding.medium : Tokens.rounding.large
    Behavior on color { CAnim {} }
    Behavior on radius { Anim { type: Anim.FastSpatial } }
    transform: ButtonPress { input: accountPress; down: accountPress.motionPressed }
    StateLayer {
        id: accountPress
        keyboardFocusable: true
        Accessible.role: Accessible.Button
        Accessible.name: SysInfo.user + " · " + Tr.tr("Users & sign-in")
        onClicked: root.clicked()
    }
    RowLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.medium
        ClippingRectangle {
            implicitWidth: 48 * Tokens.scale
            implicitHeight: implicitWidth
            radius: width / 2
            color: Colours.palette.m3tertiaryContainer
            StyledText {
                anchors.centerIn: parent
                visible: avatar.status !== Image.Ready
                text: SysInfo.user.slice(0,1).toUpperCase()
                color: Colours.palette.m3onTertiaryContainer
                font: Tokens.font.title.large
            }
            ProfileImage { id: avatar; anchors.fill: parent }
        }
        ColumnLayout {
            Layout.minimumWidth: 0
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall
            StyledText {
                Layout.fillWidth: true
                font: Tokens.font.title.medium
                text: SysInfo.user
                textFormat: Text.PlainText
                elide: Text.ElideRight
            }
            StyledText {
                Layout.fillWidth: true
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
                text: Tr.tr("Users & sign-in")
                elide: Text.ElideRight
            }
        }
    }
}
