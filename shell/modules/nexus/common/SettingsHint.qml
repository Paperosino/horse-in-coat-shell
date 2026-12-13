pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import Hyprstack.Config
import qs.components
import qs.services

// Keep popups out of inactive delegates, including the virtualized shortcut list.
Loader {
    id: root
    required property string message
    required property bool showing
    active: visible && showing && message.trim().length > 0
    anchors.centerIn: parent
    sourceComponent: Controls.ToolTip {
        id: tip
        parent: root.parent
        Config.screen: root.Config.screen
        Tokens.screen: root.Tokens.screen
        delay: 550
        timeout: 5500
        visible: root.active
        text: root.message
        padding: Tokens.padding.medium
        margins: Tokens.padding.small
        width: Math.min(body.implicitWidth + 2 * padding, 340 * Tokens.scale,
                        Math.max(1, (Controls.Overlay.overlay?.width ?? 340) - margins * 2))
        background: StyledRect {
            Tokens.screen: tip.Tokens.screen
            radius: Tokens.rounding.medium
            color: Colours.palette.m3inverseSurface
        }
        contentItem: StyledText {
            id: body
            Config.screen: tip.Config.screen
            Tokens.screen: tip.Tokens.screen
            text: tip.text
            textFormat: Text.PlainText
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            font: Tokens.font.body.small
            color: Colours.palette.m3inverseOnSurface
        }
    }
}
