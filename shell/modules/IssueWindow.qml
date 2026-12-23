pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

FloatingWindow {
    id: root
    readonly property var issue: LaunchIssues.selected
    title: Tr.tr("Error details")
    color: Colours.palette.m3surface
    implicitWidth: Math.min(540 * content.Tokens.scale, (screen?.width ?? 800) * 0.9)
    implicitHeight: Math.min(content.implicitHeight + 2 * content.Tokens.padding.large, (screen?.height ?? 800) * 0.8)
    visible: !!issue && !LaunchIssues.locked
    onClosed: LaunchIssues.selected = null
    Shortcut { sequence: "Escape"; onActivated: LaunchIssues.selected = null }
    Flickable {
        id: scroll
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentHeight: content.implicitHeight
        StyledScrollBar.vertical: StyledScrollBar { flickable: scroll }
        SettingsColumn {
            id: content
            width: scroll.width - Tokens.spacing.small
            RowLayout {
                Layout.fillWidth: true
                MaterialIcon {
                    text: "error"
                    color: Colours.palette.m3error
                    fontStyle: Tokens.font.icon.large
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.issue ? LaunchIssues.title(root.issue.name) : ""
                    textFormat: Text.PlainText
                    font: Tokens.font.title.large
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }
                IconButton {
                    icon: "close"
                    Accessible.name: Tr.tr("Close")
                    onClicked: LaunchIssues.selected = null
                }
            }
            StyledText {
                Layout.fillWidth: true
                text: LaunchIssues.labels[root.issue?.key] ?? LaunchIssues.labels.service
                wrapMode: Text.Wrap
                Layout.bottomMargin: Tokens.spacing.small
            }
            IssueActions { issue: root.issue; Layout.fillWidth: true }
        }
    }
}
