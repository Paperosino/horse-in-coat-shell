pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Hyprstack.Config
import qs.services

Row {
    id: root
    required property ShellScreen screen
    spacing: Tokens.spacing.small
    Repeater {
        model: ScriptModel { values: Plugins.enabled.filter(p => !!p.entryPoints.barWidget).map(p => p.id) }
        delegate: PluginSlot {
            required property string modelData
            pluginId: modelData
            slot: "barWidget"
            width: loadedWidget?.implicitWidth ?? 0
            height: loadedWidget?.implicitHeight ?? 0
            anchors.verticalCenter: parent.verticalCenter
            onLoaded: {
                if ("screenName" in loadedWidget) loadedWidget.screenName = root.screen.name;
                if ("screen" in loadedWidget) loadedWidget.screen = root.screen;
                if ("barWindow" in loadedWidget) loadedWidget.barWindow = QsWindow.window;
            }
        }
    }
}
