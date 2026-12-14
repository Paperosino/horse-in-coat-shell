pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Hyprstack.Config
import Hyprstack.I18n
import qs.components.containers
import qs.components.controls
import qs.services

StyledWindow {
    id: root
    required property ShellScreen modelData
    required property var controller
    required property string heading
    required property string detail
    required property string countdown
    required property string symbol
    required property real duration
    readonly property int remaining: Math.max(0, controller.secondsLeft)
    readonly property color accent: remaining <= 5 ? Colours.palette.m3error : Colours.palette.m3primary
    screen: modelData
    Config.screen: screen?.name ?? ""
    Tokens.screen: screen?.name ?? ""
    visible: !!controller.pending
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Math.max(1, Math.min(560 * Tokens.scale, screen.width - 24))
    implicitHeight: Math.max(1, Math.min(body.implicitHeight + 2 * Tokens.padding.large, screen.height - 24))
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible && screen.name === (Hypr.focusedMonitor?.name ?? Quickshell.screens[0]?.name)
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function resetFocus(): void {
        if (!visible) return;
        scroll.contentY = 0;
        restore.stateLayer.forceActiveFocus();
    }
    onVisibleChanged: if (visible) Qt.callLater(resetFocus)
    Component.onCompleted: Qt.callLater(resetFocus)

    StyledRect {
        anchors.fill: parent
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainer
        Flickable {
            id: scroll
            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            contentHeight: body.implicitHeight
            contentWidth: width
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            focus: root.visible
            Keys.onEscapePressed: if (!root.controller.busy) root.controller.revert()
            StyledScrollBar.vertical: StyledScrollBar { flickable: scroll }
            ColumnLayout {
                id: body
                width: scroll.width - Tokens.spacing.small
                spacing: Tokens.spacing.medium
                RowLayout {
                    spacing: Tokens.spacing.medium
                    StyledRect {
                        implicitWidth: 58 * Tokens.scale
                        implicitHeight: implicitWidth
                        radius: height / 2
                        color: Colours.palette.m3secondaryContainer
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: root.symbol
                            color: Colours.palette.m3onSecondaryContainer
                            fontStyle: Tokens.font.icon.large
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: root.heading
                        wrapMode: Text.Wrap
                        font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                        Accessible.role: Accessible.AlertMessage
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.detail
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Colours.palette.m3onSurfaceVariant
                }
                ShellSurface {
                    Layout.fillWidth: true
                    color: Colours.palette.m3surfaceContainerHigh
                    implicitHeight: timerBody.implicitHeight + 2 * inset
                    ColumnLayout {
                        id: timerBody
                        anchors.fill: parent
                        anchors.margins: parent.inset
                        spacing: Tokens.spacing.medium
                        RowLayout {
                            spacing: Tokens.spacing.medium
                            MaterialIcon { text: "timer"; color: root.accent; fontStyle: Tokens.font.icon.large }
                            StyledText {
                                Layout.fillWidth: true
                                text: root.countdown
                                wrapMode: Text.Wrap
                                font: Tokens.font.label.large
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 8 * Tokens.scale
                            radius: height / 2
                            color: Colours.palette.m3surfaceContainerHighest
                            Rectangle {
                                width: parent.width * Math.min(1, root.remaining / Math.max(1, root.duration))
                                height: parent.height
                                radius: height / 2
                                color: root.accent
                                Behavior on width { Anim { type: Anim.FastEffects } }
                            }
                        }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: !!root.controller.error
                    text: Tr.tr(root.controller.error || "")
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Colours.palette.m3error
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: width >= Math.max(restore.implicitWidth, keep.implicitWidth) * 2 + columnSpacing ? 2 : 1
                    rowSpacing: Tokens.spacing.small
                    columnSpacing: Tokens.spacing.small
                    TextButton {
                        id: restore
                        objectName: "restoreSettings"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: Tr.tr("Restore previous settings")
                        type: TextButton.Tonal
                        disabled: root.controller.busy
                        onClicked: root.controller.revert()
                    }
                    TextButton {
                        id: keep
                        objectName: "keepSettings"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: Tr.tr("Keep settings")
                        disabled: root.controller.busy || root.remaining === 0
                        onClicked: root.controller.confirm()
                    }
                }
            }
        }
    }
}
