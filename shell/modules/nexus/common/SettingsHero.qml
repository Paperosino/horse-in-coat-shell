pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services

// Illustrations are supplied by the page so their bindings only live while
// that page is loaded. On a small viewport the caption stays readable.
StyledRect {
    id: hero
    required property string heading
    required property string hint
    property bool warm: false
    property Component illustration
    readonly property color ink: warm ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSecondaryContainer
    readonly property color accent: warm ? Colours.palette.m3tertiary : Colours.palette.m3secondary
    readonly property int inset: Tokens.padding.large
    readonly property bool wide: width >= 500 * Tokens.scale
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: content.implicitHeight + 2 * inset
    color: warm ? Colours.palette.m3tertiaryContainer : Colours.palette.m3secondaryContainer
    radius: Tokens.rounding.extraLarge
    border.width: GlobalConfig.appearance.highContrast ? Tokens.scale : 0
    border.color: ink
    GridLayout {
        id: content
        anchors { left:parent.left; right:parent.right; top:parent.top; margins:hero.inset }
        columns: hero.wide ? 2 : 1
        columnSpacing: hero.inset
        rowSpacing: Tokens.spacing.medium
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Tokens.spacing.extraSmall
            StyledText {
                Layout.fillWidth: true
                text: hero.heading
                textFormat: Text.PlainText
                color: hero.ink
                font: Tokens.font.title.medium
                wrapMode: Text.Wrap
            }
            StyledText {
                Layout.fillWidth: true
                text: hero.hint
                textFormat: Text.PlainText
                color: hero.ink
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }
        }
        Item {
            Layout.alignment: Qt.AlignHCenter
            objectName: "previewArt"
            Layout.preferredWidth: Math.min(content.width, 220 * Tokens.scale)
            Layout.preferredHeight: 88 * Tokens.scale
            visible: content.width >= 150 * Tokens.scale
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.84
                height: parent.height * 0.86
                radius: height / 2
                rotation: -6
                color: Qt.alpha(hero.accent, 0.17)
            }
            Loader {
                anchors.fill: parent
                active: parent.visible
                sourceComponent: hero.illustration
            }
        }
    }
}
