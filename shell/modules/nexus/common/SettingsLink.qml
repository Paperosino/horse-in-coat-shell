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
    property bool unread: false
    property bool featured: false
    property int tone: 0
    signal clicked
    Layout.fillWidth: true
    Layout.fillHeight: true
    implicitHeight: Math.max((compact ? 76 : 104) * Tokens.scale, content.implicitHeight + (compact ? Tokens.padding.medium : Tokens.padding.large) * 2)
    radius: featured ? Tokens.rounding.extraLarge : Tokens.rounding.large
    color: layerObject.containsMouse ? Colours.palette.m3surfaceContainerHighest
        : featured && !GlobalConfig.appearance.highContrast ? Qt.alpha(tone === 2 ? Colours.palette.m3tertiaryContainer : Colours.palette.m3secondaryContainer, 0.62)
        : Colours.palette.m3surfaceContainerHigh
    border.width: compact && !GlobalConfig.appearance.highContrast ? 0 : Tokens.scale
    border.color: Qt.alpha(Colours.palette.m3outlineVariant, GlobalConfig.appearance.highContrast ? 1 : 0.3)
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
        anchors.margins: root.compact ? Tokens.padding.medium : Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium
        SettingsEmblem {
            symbol: root.icon
            tone: root.tone
            extent: (root.compact ? 38 : 48) * Tokens.scale
            emphasized: layerObject.containsMouse
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Tokens.spacing.extraSmall
            StyledText { Layout.fillWidth: true; text: root.title; font: root.compact ? Tokens.font.title.small : Tokens.font.title.medium; wrapMode: Text.WrapAtWordBoundaryOrAnywhere }
            StyledText { Layout.fillWidth: true; visible: !!text; text: root.description; textFormat: Text.PlainText; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.body.small; wrapMode: Text.WrapAtWordBoundaryOrAnywhere }
        }
        MaterialIcon {
            text: root.unread ? "star" : "chevron_right"
            fill: root.unread ? 1 : 0
            color: root.unread ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
        }
    }
}
