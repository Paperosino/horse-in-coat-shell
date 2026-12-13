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

    property real volume
    property bool muted
    property real sourceVolume
    property bool sourceMuted
    readonly property real brightness: monitor?.brightness ?? 1

    Timer { id: startup; interval: 700; running: true }
    onHoveredChanged: if (!hovered && screenState.osd && !timer.running) timer.restart()

    property string adjustedControl: ""
    Timer { id: numeric; interval: 500; onTriggered: root.adjustedControl = "" }

    function show(control = ""): void {
        if (startup.running || !Config.osd.enabled) return;
        adjustedControl = control;
        if (control) numeric.restart();
        else numeric.stop();
        screenState.osd = true;
        timer.restart();
    }

    Component.onCompleted: {
        volume = Audio.volume;
        muted = Audio.muted;
        sourceVolume = Audio.sourceVolume;
        sourceMuted = Audio.sourceMuted;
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
            root.muted = Audio.muted;
            root.show();
        }

        function onVolumeChanged(): void {
            root.volume = Audio.volume;
            root.show("volume");
        }

        function onSourceMutedChanged(): void {
            root.sourceMuted = Audio.sourceMuted;
            root.show();
        }

        function onSourceVolumeChanged(): void {
            root.sourceVolume = Audio.sourceVolume;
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

        interval: root.Config.osd.hideDelay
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
