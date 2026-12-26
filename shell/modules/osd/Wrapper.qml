pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Hyprstack.Config
import qs.components
import qs.services

Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property bool sidebarOrSessionVisible

    property bool hovered
    readonly property Brightness.Monitor monitor: Brightness.getMonitorForScreen(root.screen)
    readonly property bool shouldBeActive: screenState.osd && Config.osd.enabled && !(screenState.utilities && Config.utilities.enabled)
    property real offsetScale: shouldBeActive ? 0 : 1
    property real sidebarOffset: sidebarOrSessionVisible ? 12 : 0

    readonly property real volume: Audio.volume
    readonly property bool muted: Audio.muted
    readonly property real sourceVolume: Audio.sourceVolume
    readonly property bool sourceMuted: Audio.sourceMuted
    readonly property real brightness: monitor?.brightness ?? 1

    Timer { id: startup; interval: 700; running: true }
    onHoveredChanged: {
        if (hovered) timer.stop();
        else if (screenState.osd) timer.restart();
    }

    readonly property bool indicatorsEnabled: Config.osd.enabled
    onIndicatorsEnabledChanged: {
        if (indicatorsEnabled || !screenState) return;
        screenState.osd = false;
        hovered = false;
        timer.stop();
        numeric.stop();
        adjustedControl = "";
    }

    property string adjustedControl: ""
    Timer { id: numeric; interval: 500; onTriggered: root.adjustedControl = "" }

    function show(control = ""): void {
        if (startup.running || !Config.osd.enabled) return;
        if (control === "brightness" && !Config.osd.enableBrightness) return;
        if ((control === "sourceVolume" || control === "sourceMuted")
                && (!Config.osd.enableMicrophone || (Config.osd.enableBrightness && screenState.session))) return;
        adjustedControl = control;
        if (control) numeric.restart();
        else numeric.stop();
        screenState.osd = true;
        if (!hovered) timer.restart();
    }

    visible: offsetScale < 1
    anchors.rightMargin: (-implicitWidth - 5 - sidebarOffset) * offsetScale
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight
    opacity: 1 - offsetScale

    Behavior on offsetScale {
        Anim {}
    }

    Connections {
        function onMutedChanged(): void {
            root.show();
        }

        function onVolumeChanged(): void {
            root.show("volume");
        }

        function onSourceMutedChanged(): void {
            root.show("sourceMuted");
        }

        function onSourceVolumeChanged(): void {
            root.show("sourceVolume");
        }

        target: Audio
    }

    Connections {
        function onAdjusted(): void {
            root.show("brightness");
        }

        target: root.monitor
    }

    Timer {
        id: timer

        interval: Math.max(250, Math.min(10000, root.Config.osd.hideDelay))
        onTriggered: {
            if (!root.hovered)
                root.screenState.osd = false;
        }
    }

    Loader {
        id: content

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left

        asynchronous: true
        active: root.shouldBeActive || root.visible

        sourceComponent: Content {
            adjustedControl: root.adjustedControl
            monitor: root.monitor
            screenState: root.screenState
            volume: root.volume
            muted: root.muted
            sourceVolume: root.sourceVolume
            sourceMuted: root.sourceMuted
            brightness: root.brightness
        }
    }
}
