pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.modules.onboarding
import qs.services

IconButton {
    id: root
    required property string topic
    required property string heading
    property bool requested: false
    readonly property bool loaded: movie.status === Loader.Ready
    readonly property bool layouts: topic === "windows"
    property string selection: ""
    readonly property string recording: layouts ? selection || "stacking" : topic
    objectName: "settingsDemoButton"
    visible: !!topic
    icon: "play_circle"
    type: IconButton.Tonal
    Accessible.name: Tr.tr("Play demonstrations")
    SettingsHint { showing: root.hovered && !root.pressed; message: root.Accessible.name }
    onClicked: {
        if (layouts) selection = LayoutModes.modes.some(m => m.id === LayoutModes.mode) ? LayoutModes.mode : "stacking";
        requested = true;
    }
    onVisibleChanged: if (!visible) requested = false
    SettingsSheet {
        id: sheet
        title: root.heading
        requested: root.requested
        onDismissed: root.requested = false
        Loader {
            id: movie
            Layout.fillWidth: true
            Layout.preferredHeight: width * 9 / 16
            active: sheet.visible && root.requested
            sourceComponent: DemoCard {
                demoId: root.recording
                localPlayback: true
                playing: !GlobalConfig.appearance.reducedMotion
            }
        }
        SelectRow {
            visible: root.layouts
            label: Tr.tr("Window layout")
            menuItems: [stack, tile, scroll, canvas]
            active: menuItems.find(m => m.value === root.selection) ?? stack
            updateActiveOnSelection: false
            onSelected: item => root.selection = item.value
            MenuItem { id: stack; text: Tr.tr("Stacking"); value: "stacking" }
            MenuItem { id: tile; text: Tr.tr("Tiling"); value: "tiling" }
            MenuItem { id: scroll; text: Tr.tr("Scrolling"); value: "scrolling" }
            MenuItem { id: canvas; text: Tr.tr("Infinite canvas"); value: "canvas" }
        }
    }
}
