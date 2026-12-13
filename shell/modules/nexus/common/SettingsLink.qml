pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services
StyledRect {
    id: root
    required property string title
    property string description
    property string icon: "settings"
    property bool compact: false
    // Stable colours by purpose, independent of ordering, pinning or translation.
    property string category: ""
    readonly property bool personal: ["personalisation", "language", "accessibility"].includes(category)
    readonly property bool connected: ["devices", "connections", "applications"].includes(category)
    signal clicked
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumWidth: 0
    Layout.preferredWidth: 1
    implicitHeight: Math.max(68 * Tokens.scale, content.implicitHeight + Tokens.padding.large * 2)
    radius: Tokens.rounding.large
    color: layerObject.containsMouse ? Colours.palette.m3surfaceContainerHighest : Colours.palette.m3surfaceContainerHigh
    border.width: GlobalConfig.appearance.highContrast ? Tokens.scale : 0
    border.color: Colours.palette.m3outline
    Behavior on color { CAnim {} }
    transform: ButtonPress { input: layerObject; down: layerObject.motionPressed }
    StateLayer {
        id: layerObject
        radius: root.radius
        keyboardFocusable: true
        Accessible.name: root.title
        Accessible.description: root.description
        Accessible.role: Accessible.Button
        onClicked: root.clicked()
    }
    RowLayout {
        id: content
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.large
        StyledRect {
            implicitWidth: 38 * Tokens.scale
            implicitHeight: implicitWidth
            radius: Tokens.rounding.medium
            color: root.personal ? Colours.palette.m3tertiaryContainer : root.connected
                ? Colours.palette.m3secondaryContainer : Colours.palette.m3primaryContainer
            MaterialIcon {
                anchors.centerIn: parent
                text: root.icon
                color: root.personal ? Colours.palette.m3onTertiaryContainer : root.connected
                    ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onPrimaryContainer
                fontStyle: Tokens.font.icon.medium
                fill: layerObject.containsMouse ? 1 : 0
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Tokens.spacing.extraSmall
            StyledText { Layout.fillWidth: true; text: root.title; font: root.compact ? Tokens.font.body.medium : Tokens.font.title.small; wrapMode: Text.WrapAtWordBoundaryOrAnywhere }
            StyledText { Layout.fillWidth: true; visible: !!text; text: root.description; textFormat: Text.PlainText; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.body.small; wrapMode: Text.WrapAtWordBoundaryOrAnywhere }
        }
        MaterialIcon {
            text: "chevron_right"
            fontStyle: Tokens.font.icon.small
            color: Colours.palette.m3onSurfaceVariant
        }
    }
}
