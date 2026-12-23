import QtQuick
import QtQuick.Layouts
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.effects
import qs.services
import qs.components.controls

StyledRect {
    id: root

    required property Toast modelData

    anchors.left: parent.left
    anchors.right: parent.right
    implicitHeight: layout.implicitHeight + Tokens.padding.large

    radius: Tokens.rounding.large
    color: {
        if (root.modelData.type === Toast.Success)
            return Colours.palette.m3successContainer;
        if (root.modelData.type === Toast.Warning)
            return Colours.palette.m3secondary;
        if (root.modelData.type === Toast.Error)
            return Colours.palette.m3errorContainer;
        return Colours.palette.m3surface;
    }

    border.width: 1
    border.color: {
        let colour = Colours.palette.m3outlineVariant;
        if (root.modelData.type === Toast.Success)
            colour = Colours.palette.m3success;
        if (root.modelData.type === Toast.Warning)
            colour = Colours.palette.m3secondaryContainer;
        if (root.modelData.type === Toast.Error)
            colour = Colours.palette.m3error;
        return Qt.alpha(colour, 0.3);
    }

    Elevation {
        anchors.fill: parent
        radius: parent.radius
        opacity: parent.opacity
        z: -1
        level: 3
    }

    RowLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.small
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        StyledRect {
            radius: Tokens.rounding.large
            color: {
                if (root.modelData.type === Toast.Success)
                    return Colours.palette.m3success;
                if (root.modelData.type === Toast.Warning)
                    return Colours.palette.m3secondaryContainer;
                if (root.modelData.type === Toast.Error)
                    return Colours.palette.m3error;
                return Colours.palette.m3surfaceContainerHigh;
            }

            implicitWidth: implicitHeight
            implicitHeight: icon.implicitHeight + Tokens.padding.large

            MaterialIcon {
                id: icon

                anchors.centerIn: parent
                text: root.modelData.icon
                color: {
                    if (root.modelData.type === Toast.Success)
                        return Colours.palette.m3onSuccess;
                    if (root.modelData.type === Toast.Warning)
                        return Colours.palette.m3onSecondaryContainer;
                    if (root.modelData.type === Toast.Error)
                        return Colours.palette.m3onError;
                    return Colours.palette.m3onSurfaceVariant;
                }
                fontStyle: Tokens.font.icon.builders.large.scale(1.2).build()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: title

                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: Tr.trMarked(root.modelData.title)
                color: {
                    if (root.modelData.type === Toast.Success)
                        return Colours.palette.m3onSuccessContainer;
                    if (root.modelData.type === Toast.Warning)
                        return Colours.palette.m3onSecondary;
                    if (root.modelData.type === Toast.Error)
                        return Colours.palette.m3onErrorContainer;
                    return Colours.palette.m3onSurface;
                }
                font: Tokens.font.title.small
                wrapMode: root.modelData.issue.repairId ? Text.Wrap : Text.NoWrap
                maximumLineCount: root.modelData.issue.repairId ? 2 : 1
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                textFormat: root.modelData.issue.stamp ? Text.PlainText : Text.StyledText
                wrapMode: root.modelData.issue.stamp ? Text.Wrap : Text.NoWrap
                maximumLineCount: root.modelData.issue.repairId ? 5 : 3
                text: Tr.trMarked(root.modelData.message)
                color: {
                    if (root.modelData.type === Toast.Success)
                        return Colours.palette.m3onSuccessContainer;
                    if (root.modelData.type === Toast.Warning)
                        return Colours.palette.m3onSecondary;
                    if (root.modelData.type === Toast.Error)
                        return Colours.palette.m3onErrorContainer;
                    return Colours.palette.m3onSurface;
                }
                opacity: 0.8
                elide: Text.ElideRight
            }
            IconTextButton {
                objectName: "undoRepair"
                visible: !!root.modelData.issue.repairId
                Layout.topMargin: Tokens.spacing.small
                icon: "undo"
                text: Tr.tr("Undo repair")
                enabled: !LaunchIssues.busy
                onClicked: {
                    if (root.modelData.issue.healingId) SelfHealing.undo(root.modelData.issue.healingId);
                    else LaunchIssues.undo({id: root.modelData.issue.repairId});
                    root.modelData.close();
                }
            }
        }
        MaterialIcon {
            visible: !!root.modelData.issue.stamp
            text: "chevron_right"
            color: title.color
            fontStyle: Tokens.font.icon.medium
        }
    }

    Behavior on border.color {
        CAnim {}
    }
}
