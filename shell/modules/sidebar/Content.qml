pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services
import qs.modules.extensions

Item {
    id: root

    required property Props props
    required property ScreenState screenState

    ColumnLayout {
        id: layout

        anchors.fill: parent
        spacing: Tokens.spacing.medium

        Repeater {
            model: ScriptModel { values: root.screenState.sidebar ? Plugins.enabled.filter(p=>!!p.entryPoints.sidebarWidget).map(p=>p.id) : [] }
            delegate: PluginSlot {
                required property string modelData
                pluginId: modelData
                slot: "sidebarWidget"
                Layout.fillWidth: true
                Layout.maximumHeight: root.height*0.3
                clip: true
            }
        }
        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true

            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow

            NotifDock {
                objectName: "sidebarNotifications"

                props: root.props
                screenState: root.screenState
            }
        }

        StyledRect {
            Layout.topMargin: Tokens.padding.large - layout.spacing
            Layout.fillWidth: true
            implicitHeight: 1 * Tokens.scale

            color: Colours.tPalette.m3outlineVariant
        }
    }
}
