pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services
import qs.modules.nexus.common

ConnectedRect {
    id: root

    property alias label: label.text
    property string subtext
    property alias value: valueLabel.text
    property string icon
    property color iconColour: Colours.palette.m3onSurfaceVariant
    property Component leadingComponent: icon ? iconComp : null

    Layout.fillWidth: true
    implicitHeight: Math.max(60 * Tokens.scale, rowLayout.implicitHeight + rowLayout.anchors.margins * 2)

    Component {
        id: iconComp

        MaterialIcon {
            text: root.icon
            color: root.iconColour
            fontStyle: Tokens.font.icon.small
        }
    }

    // Use a second line for prose instead of wrapping it in the right half.
    TextMetrics {
        id: measured
        font: Tokens.font.body.medium
        text: valueLabel.text
    }
    readonly property bool stacked: valueLabel.text.length > 0 && (width < 440 * Tokens.scale
        || measured.advanceWidth > width * 0.65 || valueLabel.text.includes("\n"))

    GridLayout {
        id: rowLayout

        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        columns: root.stacked ? 2 : 3
        rowSpacing: Tokens.spacing.extraSmall
        columnSpacing: Tokens.spacing.medium

        Loader {
            visible: !!root.leadingComponent
            active: visible
            sourceComponent: root.leadingComponent
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Tokens.spacing.extraSmall

            StyledText {
                id: label

                Layout.fillWidth: true
                font: Tokens.font.body.medium
                Layout.minimumWidth: 0
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtext
                text: root.subtext
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                Layout.minimumWidth: 0
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }

        StyledText {
            id: valueLabel

            Layout.columnSpan: root.stacked ? 2 : 1
            Layout.fillWidth: root.stacked
            Layout.maximumWidth: root.stacked ? rowLayout.width : root.width / 2
            textFormat: Text.PlainText
            Layout.minimumWidth: 0
            horizontalAlignment: root.stacked ? Text.AlignLeft : Text.AlignRight
            color: Colours.palette.m3onSurfaceVariant
            font: root.stacked ? Tokens.font.body.small : Tokens.font.body.medium
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }
    }
}
