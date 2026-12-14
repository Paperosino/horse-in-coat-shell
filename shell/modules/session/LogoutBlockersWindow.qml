pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services

// Modal presentation only: cancellation/commit remain owned by LogoutFlow.
PanelWindow {
    id: root

    property var blockers: []
    property bool cancelEnabled: true
    property bool forceEnabled: true
    signal cancelRequested()
    signal forceRequested()

    property string title: Tr.tr("Applications preventing sign out")
    anchors {left:true;right:true;top:true;bottom:true}
    exclusionMode:ExclusionMode.Ignore
    WlrLayershell.namespace:"hics-logout-confirmation"
    WlrLayershell.layer:WlrLayer.Overlay
    WlrLayershell.keyboardFocus:visible?WlrKeyboardFocus.Exclusive:WlrKeyboardFocus.None
    color: Qt.alpha(Colours.palette.m3scrim,0.45)
    contentItem.Config.screen: screen?.name ?? ""
    contentItem.Tokens.screen: screen?.name ?? ""
    onVisibleChanged: if(visible)screen=Quickshell.screens.find(s=>s.name===Hypr.focusedMonitor?.name)??Quickshell.screens[0]
    onBackingWindowVisibleChanged: if (backingWindowVisible) card.forceActiveFocus()
    HyprlandFocusGrab {active:root.visible;windows:[root];onCleared:if(root.cancelEnabled)root.cancelRequested()}
    MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons;onClicked:if(root.cancelEnabled)root.cancelRequested()}
    ShellSurface {
        id:card
        dialog: true
        border.width: 0
        anchors.centerIn:parent
        width:Math.min(520*Tokens.scale,parent.width-24*Tokens.scale)
        height:Math.min(dialogContent.implicitHeight + 2 * inset, parent.height-24*Tokens.scale)
        focus:root.visible
        Keys.onEscapePressed:if(root.cancelEnabled)root.cancelRequested()
        MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons}

    ColumnLayout {
        id: dialogContent
        objectName: "logoutDialogContent"
        anchors.fill: parent
        anchors.margins: card.inset
        spacing: card.gap

        StyledText {
            text: root.title
            font: Tokens.font.title.builders.large.weight(Font.Bold).build()
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
        }
        StyledText {
            text: Tr.tr("Return to these applications to save your work or respond to their warnings.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
        }
        ListView {
            id: list
            objectName: "logoutBlockerList"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.fillHeight: true
            Layout.preferredHeight: Math.min(contentHeight, 230 * Tokens.scale)
            Layout.minimumHeight: 0
            clip: true
            spacing: Tokens.spacing.small
            model: root.blockers
            delegate: StyledRect {
                id: row
                required property var modelData
                width: list.width
                implicitHeight: rowContent.implicitHeight + Tokens.padding.medium * 2
                color: Colours.palette.m3surfaceContainerHigh
                radius: Tokens.rounding.medium
                ColumnLayout {
                    id: rowContent
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.small
                    StyledText {
                        objectName: "logoutBlockerName"
                        textFormat: Text.PlainText
                        text: String(row.modelData.name ?? "")
                        font: Tokens.font.title.small
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                    }
                    StyledText {
                        objectName: "logoutBlockerReason"
                        textFormat: Text.PlainText
                        text: String(row.modelData.reason ?? "")
                        visible: text.length > 0
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                    }
                }
            }
        }
        StyledText {
            font: Tokens.font.label.large
            text: Tr.tr("Forcing sign out can cause unsaved work to be lost.")
            color: Colours.palette.m3error
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.minimumWidth: 0
        }
        GridLayout {
            columns: width >= 350 * Tokens.scale ? 2 : 1
            columnSpacing: card.gap
            rowSpacing: Tokens.spacing.small
            Layout.fillWidth: true
            TextButton {
                objectName: "logoutCancel"
                Layout.fillHeight: true
                disabled: !root.cancelEnabled
                type: ButtonBase.Tonal
                text: Tr.tr("Cancel")
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                onClicked: root.cancelRequested()
            }
            TextButton {
                objectName: "logoutForce"
                Layout.fillHeight: true
                disabled: !root.forceEnabled
                inactiveColour: Colours.palette.m3errorContainer
                inactiveOnColour: Colours.palette.m3onErrorContainer
                text: Tr.tr("Force sign out")
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                onClicked: root.forceRequested()
            }
        }
    }
    }
}
